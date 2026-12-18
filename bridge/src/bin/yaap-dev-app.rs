//! yaap-dev-app: a terminal stand-in for the Yaap app, for development and
//! tests. It listens where the app would, shows each request as a card, sends
//! your answer back, and withdraws cards answered in Claude, following the
//! rules the real app must follow (`yaap_bridge::cards`).
//!
//!   yaap-dev-app                   interactive: answer cards by typing
//!   yaap-dev-app --auto allow      answer everything at once (allow | deny | pass)
//!   yaap-dev-app --log FILE        also append every message to FILE (JSON lines)
//!   yaap-dev-app --quiet-events    don't print session events

#[cfg(not(unix))]
fn main() {
    eprintln!("yaap-dev-app needs macOS or Linux for now.");
    std::process::exit(1);
}

#[cfg(unix)]
fn main() {
    app::main()
}

#[cfg(unix)]
mod app {
    use serde_json::{json, Map, Value};
    use std::fs::{self, File, OpenOptions};
    use std::io::{self, BufRead, BufReader, Write};
    use std::os::unix::fs::PermissionsExt;
    use std::os::unix::net::{UnixListener, UnixStream};
    use std::path::{Path, PathBuf};
    use std::sync::{Arc, Mutex};
    use yaap_bridge::cards::{self, Settled};
    use yaap_bridge::protocol::{self, Decision, Kind};
    use yaap_bridge::{now_ms, paths, transport};

    struct Card {
        number: u64,
        id: String,
        kind: Kind,
        sent_at: u64,
        hook: Value,
        host: Value,
        stream: UnixStream,
    }

    #[derive(Default)]
    struct State {
        cards: Vec<Card>,
        next_number: u64,
    }

    #[derive(Clone, Default)]
    struct Options {
        auto: Option<String>,
        log: Option<PathBuf>,
        quiet_events: bool,
    }

    #[derive(Clone)]
    struct Ctx {
        state: Arc<Mutex<State>>,
        options: Options,
        log: Option<Arc<Mutex<File>>>,
    }

    pub fn main() {
        let options = parse_args();
        let Some(path) = paths::socket_path() else {
            eprintln!("No socket path on this system.");
            std::process::exit(1);
        };
        let listener = match listen(&path) {
            Ok(l) => l,
            Err(e) => {
                eprintln!("Can't listen on {}: {e}", path.display());
                std::process::exit(1);
            }
        };
        let log = options.log.as_ref().map(|p| {
            let file = OpenOptions::new().create(true).append(true).open(p).unwrap_or_else(|e| {
                eprintln!("Can't open log {}: {e}", p.display());
                std::process::exit(1);
            });
            Arc::new(Mutex::new(file))
        });
        let ctx = Ctx { state: Arc::new(Mutex::new(State::default())), options: options.clone(), log };

        println!("Yaap dev app listening on {}", path.display());
        match &options.auto {
            Some(action) => println!("Answering everything with: {action}"),
            None => print_help(),
        }

        let accept_ctx = ctx.clone();
        std::thread::spawn(move || {
            for stream in listener.incoming().flatten() {
                let ctx = accept_ctx.clone();
                std::thread::spawn(move || handle(stream, &ctx));
            }
        });

        if options.auto.is_some() {
            loop {
                std::thread::park();
            }
        }
        input_loop(&ctx);
        let _ = fs::remove_file(&path);
    }

    fn parse_args() -> Options {
        let mut options = Options::default();
        let mut args = std::env::args().skip(1);
        while let Some(arg) = args.next() {
            match arg.as_str() {
                "--auto" => match args.next().as_deref() {
                    Some(a @ ("allow" | "deny" | "pass")) => options.auto = Some(a.to_string()),
                    _ => usage("--auto takes allow, deny or pass"),
                },
                "--log" => options.log = Some(PathBuf::from(args.next().unwrap_or_else(|| usage("--log takes a file")))),
                "--quiet-events" => options.quiet_events = true,
                "-h" | "--help" => usage(""),
                other => usage(&format!("unknown option {other}")),
            }
        }
        options
    }

    fn usage(problem: &str) -> ! {
        if !problem.is_empty() {
            eprintln!("{problem}\n");
        }
        eprintln!("usage: yaap-dev-app [--auto allow|deny|pass] [--log FILE] [--quiet-events]");
        std::process::exit(if problem.is_empty() { 0 } else { 2 });
    }

    /// Binds the socket in a folder only you can open, replacing a stale one.
    fn listen(path: &Path) -> io::Result<UnixListener> {
        if let Some(dir) = path.parent() {
            if !dir.exists() {
                fs::create_dir_all(dir)?;
                fs::set_permissions(dir, fs::Permissions::from_mode(0o700))?;
            }
        }
        if path.exists() {
            if UnixStream::connect(path).is_ok() {
                return Err(io::Error::new(io::ErrorKind::AddrInUse, "another Yaap app is already listening"));
            }
            fs::remove_file(path)?;
        }
        let listener = UnixListener::bind(path)?;
        fs::set_permissions(path, fs::Permissions::from_mode(0o600))?;
        Ok(listener)
    }

    fn record(ctx: &Ctx, direction: &str, message: &Value) {
        if let Some(log) = &ctx.log {
            if let Ok(mut file) = log.lock() {
                // One write per line, so readers never see half a line.
                let line = format!("{}\n", json!({"t": now_ms(), "dir": direction, "message": message}));
                let _ = file.write_all(line.as_bytes());
            }
        }
    }

    fn handle(stream: UnixStream, ctx: &Ctx) {
        let Ok(read_half) = stream.try_clone() else { return };
        let mut reader = BufReader::new(read_half);
        let mut line = String::new();
        if reader.read_line(&mut line).unwrap_or(0) == 0 {
            return;
        }
        let Ok(message) = serde_json::from_str::<Value>(&line) else { return };
        record(ctx, "in", &message);
        match message["type"].as_str() {
            Some("event") => on_event(ctx, &message),
            Some("request") => on_request(ctx, &message, stream, reader),
            _ => {}
        }
    }

    fn on_request(ctx: &Ctx, message: &Value, mut stream: UnixStream, mut reader: BufReader<UnixStream>) {
        let id = message["id"].as_str().unwrap_or_default().to_string();
        let Some(kind) = message["kind"].as_str().and_then(Kind::parse) else { return };
        if message["v"] != protocol::VERSION {
            println!("! request with protocol v{} ignored (this app speaks v{})", message["v"], protocol::VERSION);
            let _ = transport::send(&mut stream, &protocol::decision_message(&id, &Decision::Pass));
            return;
        }
        let hook = message["hook"].clone();

        if protocol::is_host_internal_tool(&hook) {
            let reply = protocol::decision_message(&id, &Decision::Pass);
            record(ctx, "out", &reply);
            let _ = transport::send(&mut stream, &reply);
            println!("{} {} → pass (the Desktop app's own tool)", kind.as_str(), headline(&hook));
            return;
        }

        if let Some(action) = &ctx.options.auto {
            let decision = auto_decision(action, kind, &hook);
            let reply = protocol::decision_message(&id, &decision);
            record(ctx, "out", &reply);
            let _ = transport::send(&mut stream, &reply);
            println!("{} {} → {}", kind.as_str(), headline(&hook), action);
            return;
        }

        let number = {
            let mut state = ctx.state.lock().unwrap();
            state.next_number += 1;
            let card = Card {
                number: state.next_number,
                id: id.clone(),
                kind,
                sent_at: message["sentAt"].as_u64().unwrap_or(0),
                hook,
                host: message["host"].clone(),
                stream,
            };
            print_card(&card, state.cards.is_empty());
            state.cards.push(card);
            state.next_number
        };

        // Wait for the bridge to go away: after our answer, or because the
        // hook ended (timed out, or Claude Code stopped).
        let mut rest = String::new();
        let _ = reader.read_line(&mut rest);
        let mut state = ctx.state.lock().unwrap();
        if let Some(pos) = state.cards.iter().position(|c| c.id == id) {
            state.cards.remove(pos);
            println!("✕ #{number} withdrawn: the hook ended (timed out, or Claude stopped)");
        }
    }

    fn auto_decision(action: &str, kind: Kind, hook: &Value) -> Decision {
        match (action, kind) {
            ("allow", Kind::Permission) => Decision::Allow { updated_permissions: vec![] },
            ("deny", Kind::Permission) => Decision::Deny { message: None },
            ("allow", Kind::Question) => {
                // The first option of every question.
                let mut answers = Map::new();
                for q in hook["tool_input"]["questions"].as_array().into_iter().flatten() {
                    if let (Some(text), Some(label)) = (q["question"].as_str(), q["options"][0]["label"].as_str()) {
                        answers.insert(text.to_string(), Value::String(label.to_string()));
                    }
                }
                Decision::Answer { answers }
            }
            _ => Decision::Pass,
        }
    }

    fn on_event(ctx: &Ctx, message: &Value) {
        let hook = &message["hook"];
        let sent_at = message["sentAt"].as_u64().unwrap_or(0);
        if !ctx.options.quiet_events && !protocol::is_host_internal_tool(hook) {
            let detail = [&hook["tool_name"], &hook["notification_type"], &hook["source"], &hook["reason"]]
                .iter()
                .find_map(|v| v.as_str())
                .unwrap_or("");
            println!(
                "· {} {} · {} · session {}",
                hook["hook_event_name"].as_str().unwrap_or("?"),
                detail,
                message["host"]["app"].as_str().unwrap_or("?"),
                short(hook["session_id"].as_str().unwrap_or("?")),
            );
        }
        let mut state = ctx.state.lock().unwrap();
        let mut kept = Vec::new();
        for mut card in std::mem::take(&mut state.cards) {
            match cards::settles(&card.hook, card.sent_at, hook, sent_at) {
                Some(why) => {
                    let reply = protocol::decision_message(&card.id, &Decision::Pass);
                    record(ctx, "out", &reply);
                    let _ = transport::send(&mut card.stream, &reply);
                    let reason = match why {
                        Settled::ToolRan => "it ran, so it was allowed in Claude",
                        Settled::SessionMovedOn => "the session moved on (answered in Claude)",
                        Settled::SessionIdle => "the session is idle",
                    };
                    println!("✕ #{} withdrawn: {reason}", card.number);
                }
                None => kept.push(card),
            }
        }
        state.cards = kept;
    }

    fn input_loop(ctx: &Ctx) {
        let stdin = io::stdin();
        let mut lines = stdin.lock().lines();
        while let Some(Ok(line)) = lines.next() {
            match line.trim() {
                "" => {}
                "q" | "quit" => break,
                "h" | "?" | "help" => print_help(),
                "l" | "list" => {
                    let state = ctx.state.lock().unwrap();
                    if state.cards.is_empty() {
                        println!("No cards waiting.");
                    }
                    for (i, card) in state.cards.iter().enumerate() {
                        print_card(card, i == 0);
                    }
                }
                command => act(ctx, command, &mut lines),
            }
        }
    }

    fn print_help() {
        println!("Commands act on the oldest card: a allow (or answer) · d deny · p answer in Claude instead");
        println!("  1, 2… always-allow option · l list cards · h help · q quit");
    }

    fn act(ctx: &Ctx, command: &str, lines: &mut impl Iterator<Item = io::Result<String>>) {
        let (id, kind, hook) = {
            let state = ctx.state.lock().unwrap();
            match state.cards.first() {
                Some(card) => (card.id.clone(), card.kind, card.hook.clone()),
                None => return println!("No cards waiting."),
            }
        };
        let decision = match (kind, command) {
            (_, "p") => Decision::Pass,
            (Kind::Permission, "a") => Decision::Allow { updated_permissions: vec![] },
            (Kind::Permission, "d") => Decision::Deny { message: None },
            (Kind::Permission, n) if n.parse::<usize>().is_ok() => {
                let options = protocol::always_allow_options(&hook);
                match n.parse::<usize>().ok().and_then(|i| i.checked_sub(1)).and_then(|i| options.get(i)) {
                    Some(option) => Decision::Allow { updated_permissions: vec![option.clone()] },
                    None => return println!("No always-allow option {n}."),
                }
            }
            (Kind::Question, "a") => match ask_questions(&hook, lines) {
                Some(answers) => Decision::Answer { answers },
                None => return println!("Not answered; the card is still waiting."),
            },
            (Kind::Question, "d") => Decision::Pass,
            _ => return println!("Unknown command for this card (h for help)."),
        };
        let mut state = ctx.state.lock().unwrap();
        let Some(pos) = state.cards.iter().position(|c| c.id == id) else {
            return println!("That card was already dealt with in Claude.");
        };
        let mut card = state.cards.remove(pos);
        let reply = protocol::decision_message(&card.id, &decision);
        record(ctx, "out", &reply);
        match transport::send(&mut card.stream, &reply) {
            Ok(()) => println!("✓ #{} sent: {}", card.number, reply["action"].as_str().unwrap_or("?")),
            Err(e) => println!("! #{} couldn't be sent ({e}): the hook had already ended", card.number),
        }
        if let Some(next) = state.cards.first() {
            print_card(next, true);
        }
    }

    fn ask_questions(hook: &Value, lines: &mut impl Iterator<Item = io::Result<String>>) -> Option<Map<String, Value>> {
        let mut answers = Map::new();
        for (i, q) in hook["tool_input"]["questions"].as_array()?.iter().enumerate() {
            let text = q["question"].as_str()?;
            let labels: Vec<&str> = q["options"].as_array()?.iter().filter_map(|o| o["label"].as_str()).collect();
            let multi = q["multiSelect"].as_bool().unwrap_or(false);
            println!("Q{} {text}", i + 1);
            for (n, label) in labels.iter().enumerate() {
                println!("   {}) {label}", n + 1);
            }
            println!(
                "   {} or type your own answer; empty line cancels",
                if multi { "numbers like 1,3" } else { "a number" }
            );
            print!("answer> ");
            let _ = io::stdout().flush();
            let input = lines.next()?.ok()?;
            let input = input.trim();
            if input.is_empty() {
                return None;
            }
            let picks: Option<Vec<&str>> = input
                .split(|c: char| c == ',' || c.is_whitespace())
                .filter(|s| !s.is_empty())
                .map(|s| s.parse::<usize>().ok().and_then(|n| n.checked_sub(1)).and_then(|n| labels.get(n).copied()))
                .collect();
            let answer = match picks {
                Some(p) if !p.is_empty() && (multi || p.len() == 1) => p.join(", "),
                _ => input.to_string(),
            };
            answers.insert(text.to_string(), Value::String(answer));
        }
        Some(answers)
    }

    fn short(session: &str) -> String {
        session.chars().take(8).collect()
    }

    fn clip(text: &str, max: usize) -> String {
        if text.chars().count() <= max {
            text.to_string()
        } else {
            format!("{}…", text.chars().take(max).collect::<String>())
        }
    }

    fn project(hook: &Value) -> String {
        hook["cwd"].as_str().and_then(|c| c.rsplit(['/', '\\']).find(|s| !s.is_empty())).unwrap_or("?").to_string()
    }

    /// One line saying what Claude wants.
    fn headline(hook: &Value) -> String {
        let tool = hook["tool_name"].as_str().unwrap_or("?");
        let input = &hook["tool_input"];
        let what = if let Some(command) = input["command"].as_str() {
            command.to_string()
        } else if let Some(file) = input["file_path"].as_str() {
            file.to_string()
        } else if let Some(url) = input["url"].as_str() {
            url.to_string()
        } else if tool == "AskUserQuestion" {
            format!("{} question(s)", input["questions"].as_array().map_or(0, Vec::len))
        } else {
            input.to_string()
        };
        format!("{tool}: {}", clip(&what, 160))
    }

    fn print_card(card: &Card, is_next: bool) {
        let hook = &card.hook;
        println!(
            "┌ #{} · {} · {} · {} · session {}",
            card.number,
            card.kind.as_str(),
            card.host["app"].as_str().unwrap_or("?"),
            project(hook),
            short(hook["session_id"].as_str().unwrap_or("?")),
        );
        println!("│ {}", headline(hook));
        let input = &hook["tool_input"];
        if let Some(description) = input["description"].as_str() {
            println!("│   {}", clip(description, 160));
        }
        if let (Some(old), Some(new)) = (input["old_string"].as_str(), input["new_string"].as_str()) {
            println!("│   − {}", clip(old, 160));
            println!("│   + {}", clip(new, 160));
        }
        match card.kind {
            Kind::Permission => {
                let options = protocol::always_allow_options(hook);
                for (i, option) in options.iter().enumerate() {
                    println!("│ {}) {}", i + 1, protocol::describe_always_allow(option));
                }
                let extra = if options.is_empty() { String::new() } else { format!(" · 1-{} always allow", options.len()) };
                println!("└ a allow · d deny · p answer in Claude{extra}{}", if is_next { "" } else { "  (queued)" });
            }
            Kind::Question => {
                for q in input["questions"].as_array().into_iter().flatten() {
                    let labels: Vec<&str> = q["options"].as_array().into_iter().flatten().filter_map(|o| o["label"].as_str()).collect();
                    let several = if q["multiSelect"].as_bool() == Some(true) { " (several allowed)" } else { "" };
                    println!("│ {}{several}: {}", q["question"].as_str().unwrap_or("?"), labels.join(" | "));
                }
                println!("└ a answer · p answer in Claude{}", if is_next { "" } else { "  (queued)" });
            }
        }
    }
}
