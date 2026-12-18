//! The session's title, for the card's "who is asking" strip
//! (design/README.md). Claude keeps it in the session's transcript: the name
//! you gave the session (a `custom-title` line: the Desktop app's sidebar
//! name, or `/rename`), otherwise the one Claude wrote (an `ai-title` line).
//! Claude writes both again and again as the session goes, so the latest sit
//! near the end. The bridge reads only the transcript's last 256 KiB, and
//! only those two kinds of line: nothing else of the session is read.

use serde_json::Value;
use std::io::{Read, Seek, SeekFrom};
use std::path::Path;

/// How much of the transcript's end is read. Titles were 7 to 43 KB from the
/// end in a 71 MB Desktop transcript (Nov 29).
pub const TAIL: u64 = 256 * 1024;

/// Longer titles are cut, with an ellipsis.
pub const MAX_CHARS: usize = 120;

/// The title in the transcript at `path` (a `.jsonl` file), if it has one.
pub fn title(path: &Path) -> Option<String> {
    if path.extension()? != "jsonl" {
        return None;
    }
    let mut file = std::fs::File::open(path).ok()?;
    let len = file.metadata().ok()?.len();
    let start = len.saturating_sub(TAIL);
    file.seek(SeekFrom::Start(start)).ok()?;
    let mut bytes = Vec::new();
    file.take(TAIL).read_to_end(&mut bytes).ok()?;
    title_in(&bytes, start > 0)
}

/// The latest title in a transcript's tail: a name you gave wins over
/// Claude's. When the tail starts mid-file, its first line may be cut, so it
/// is skipped.
fn title_in(bytes: &[u8], starts_mid_line: bool) -> Option<String> {
    let text = String::from_utf8_lossy(bytes);
    let mut lines = text.lines();
    if starts_mid_line {
        lines.next();
    }
    let (mut named, mut written) = (None, None);
    for line in lines {
        if !line.contains("-title\"") {
            continue; // most lines are the conversation: never parsed
        }
        let Ok(record) = serde_json::from_str::<Value>(line) else { continue };
        match record["type"].as_str() {
            Some("custom-title") => named = clean(record["customTitle"].as_str()).or(named),
            Some("ai-title") => written = clean(record["aiTitle"].as_str()).or(written),
            _ => {}
        }
    }
    named.or(written)
}

/// One line, no control characters, at most `MAX_CHARS` characters.
fn clean(title: Option<&str>) -> Option<String> {
    let one_line = title?.split_whitespace().collect::<Vec<_>>().join(" ");
    let text: String = one_line.chars().filter(|c| !c.is_control()).collect();
    if text.is_empty() {
        return None;
    }
    if text.chars().count() <= MAX_CHARS {
        return Some(text);
    }
    let cut: String = text.chars().take(MAX_CHARS - 1).collect();
    Some(format!("{}…", cut.trim_end()))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Write;

    fn line(kind: &str, key: &str, title: &str) -> String {
        serde_json::json!({"type": kind, key: title, "sessionId": "s1"}).to_string()
    }

    fn named(title: &str) -> String {
        line("custom-title", "customTitle", title)
    }

    fn written(title: &str) -> String {
        line("ai-title", "aiTitle", title)
    }

    fn talk() -> String {
        serde_json::json!({"type": "user", "message": {"content": "a prompt"}}).to_string()
    }

    fn tail(lines: &[String]) -> Option<String> {
        title_in(lines.join("\n").as_bytes(), false)
    }

    #[test]
    fn the_name_you_gave_wins_over_claudes() {
        assert_eq!(tail(&[talk(), written("Claude's title"), talk()]).as_deref(), Some("Claude's title"));
        assert_eq!(tail(&[named("My name"), written("Claude's title"), talk()]).as_deref(), Some("My name"));
    }

    #[test]
    fn the_latest_of_each_wins() {
        assert_eq!(tail(&[written("Old"), talk(), written("New")]).as_deref(), Some("New"));
        assert_eq!(tail(&[named("Old"), named("New"), written("Claude's")]).as_deref(), Some("New"));
        // An empty one doesn't erase the one before.
        assert_eq!(tail(&[named("Kept"), named("  ")]).as_deref(), Some("Kept"));
    }

    #[test]
    fn no_title_yet() {
        assert_eq!(tail(&[talk(), talk()]), None);
        assert_eq!(tail(&[]), None);
        // A prompt that mentions the words is not a title.
        let mention = serde_json::json!({"type": "user", "message": {"content": "\"type\":\"ai-title\", \"aiTitle\":\"x\""}}).to_string();
        assert_eq!(tail(&[mention]), None);
    }

    #[test]
    fn titles_are_one_tidy_line() {
        assert_eq!(tail(&[written("  Fix\nthe\tqueue  ")]).as_deref(), Some("Fix the queue"));
        assert_eq!(tail(&[written("Bell\u{7} here")]).as_deref(), Some("Bell here"));
        let long = "word ".repeat(40);
        let cut = tail(&[written(&long)]).unwrap();
        assert!(cut.ends_with('…'), "{cut}");
        assert!(cut.chars().count() <= MAX_CHARS);
    }

    #[test]
    fn a_cut_first_line_is_skipped() {
        let text = format!("{}\n{}", &written("Half")[10..], talk());
        assert_eq!(title_in(text.as_bytes(), true), None);
        let text = format!("{}\n{}", &talk()[5..], written("Whole"));
        assert_eq!(title_in(text.as_bytes(), true).as_deref(), Some("Whole"));
    }

    #[test]
    fn only_the_end_of_a_long_transcript_is_read() {
        let dir = std::env::temp_dir().join(format!("yaap-session-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let path = dir.join("long.jsonl");
        let mut file = std::fs::File::create(&path).unwrap();
        // An early title, then more than TAIL of conversation, then the latest.
        writeln!(file, "{}", named("Early")).unwrap();
        let filler = talk();
        for _ in 0..(TAIL as usize / filler.len() + 10) {
            writeln!(file, "{filler}").unwrap();
        }
        writeln!(file, "{}", written("Late")).unwrap();
        drop(file);
        // The early name is beyond the tail: Claude's late title is what's there.
        assert_eq!(title(&path).as_deref(), Some("Late"));
        // Not a transcript, or not there: no title.
        assert_eq!(title(&dir.join("missing.jsonl")), None);
        let other = dir.join("notes.txt");
        std::fs::write(&other, written("No")).unwrap();
        assert_eq!(title(&other), None);
        std::fs::remove_dir_all(&dir).unwrap();
    }
}
