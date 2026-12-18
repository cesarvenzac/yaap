// Live demos of how Yaap behaves, built from the same card as the hero's
// panel and the app (card.js). Each one starts when its section is on the
// page: [data-demo="waits" | "throw" | "sleep" | "first" | "keys" | "kinds"].
// Nothing here reaches Claude.

import { $, $$, animate, reduced, isMac, icon, icons, drawIcons, replayButton } from "./common.js";
import { esc, permissionCard, strip, swap, CHIP, ARROW } from "./card.js";

const ARM_DELAY = 400;
const COMMAND = {
  kind: "command", project: "web-app", branch: "main", app: "iTerm", icon: "term",
  session: "Add retries to the API client",
  label: "Bash command", title: "Run the test suite, one file at a time",
  command: "npm test -- --runInBand", always: "npm test -- --runInBand",
};

/** A panel with one card in it, as the app draws it. */
function panelMarkup(c, { total = 1, extra = "" } = {}) {
  return `<div class="panel demo-panel" tabindex="-1">
    <div class="stack" data-depth="${Math.min(Math.max(total - 1, 0), 2)}"><div class="layers">
      <div class="ghost g2" aria-hidden="true"></div><div class="ghost g1" aria-hidden="true"></div>
      <div class="shell"><div class="p-card">${permissionCard(c, total)}</div>${extra}</div>
    </div></div>
  </div>`;
}

/** A new caption crossfades in with a little blur, never a jump. */
function say(root, html) {
  const el = $(".demo-caption", root);
  if (el.innerHTML === html) return;
  el.innerHTML = html;
  if (!reduced()) animate(el, [{ opacity: 0, filter: "blur(2px)", transform: "translateY(2px)" }, { opacity: 1, filter: "blur(0)", transform: "none" }], { duration: 180 });
}

/** Fades in and settles 8 px from above (the app's panel appearing). */
function appear(el) {
  for (const a of el.getAnimations()) a.cancel(); // a leave that ended "forwards"
  if (reduced()) return animate(el, [{ opacity: 0 }, { opacity: 1 }], { duration: 150 });
  return animate(el, [{ opacity: 0, transform: "translateY(-8px) scale(.98)" }, { opacity: 1, transform: "none" }], { duration: 200 });
}
/** Up 6 px and gone: an answered card. */
function leave(el) {
  if (reduced()) return animate(el, [{ opacity: 1 }, { opacity: 0 }], { duration: 100, fill: "forwards" });
  return animate(el, [{ opacity: 1, transform: "none" }, { opacity: 0, transform: "translateY(-6px) scale(.98)" }], { duration: 140, fill: "forwards" });
}

/** Runs `start` the first time `root` is well in view, and `pause`/`resume` as it leaves and comes back. */
function whenSeen(root, { start, pause = () => {}, resume = () => {} }) {
  let started = false;
  new IntersectionObserver(([entry]) => {
    if (entry.isIntersecting && !started) { started = true; start(); }
    else if (started) (entry.isIntersecting ? resume : pause)();
  }, { threshold: 0.35 }).observe(root);
}

// ------------------------------------------------------------ the app that asked
// Two windows on a small desktop. While iTerm, the app that asked, is in
// front, the panel waits and the menu bar keeps count; in any other app it
// shows (design/README.md, "When the panel shows").
function waits(root) {
  root.innerHTML = `<div class="stage desk">
    <div class="menubar" aria-hidden="true">
      <span class="mb-left"><b data-front-name>iTerm</b><span>Shell</span><span>Edit</span></span>
      <span class="mb-right"><span class="mb-yaap"><svg class="tsu"><use href="#tsu"/></svg><span>1</span></span><span>9:41</span></span>
    </div>
    <button class="win win-term" type="button" data-app="iTerm" aria-label="Bring iTerm, the app that asked, to the front">
      <span class="win-bar"><i></i><i></i><i></i><span>iTerm</span></span>
      <span class="win-text"><span class="dim">~/web-app $</span> claude
<span class="dim">› add retries and run the tests</span>

<span class="dim">● Waiting for permission…</span>
  Do you want to proceed?
  <b>❯ 1. Yes</b>
    2. No</span>
    </button>
    <button class="win win-web" type="button" data-app="Safari" aria-label="Bring Safari to the front">
      <span class="win-bar"><i></i><i></i><i></i><span>Safari</span></span>
      <span class="win-page"><i></i><i></i><i></i><i class="short"></i></span>
    </button>
    ${panelMarkup(COMMAND)}
    </div>
    <p class="demo-caption" aria-live="polite"></p>`;
  const panel = $(".demo-panel", root);
  let front = "iTerm";
  let auto = null;
  let shown = false;

  const show = (visible) => {
    if (visible === shown) return;
    shown = visible;
    if (visible) {
      panel.classList.remove("is-hidden");
      appear(panel);
    } else {
      animate(panel, [{ opacity: 1 }, { opacity: 0 }], { duration: 120 }).finished.then(() => !shown && panel.classList.add("is-hidden"));
    }
  };
  const bring = (app) => {
    front = app;
    for (const win of $$(".win", root)) win.classList.toggle("front", win.dataset.app === app);
    $("[data-front-name]", root).textContent = app;
    const asking = app === "iTerm";
    show(!asking);
    say(root, asking
      ? "You're in iTerm, where Claude asked. <b>The panel waits.</b>"
      : "You switched apps. <b>The panel shows up.</b>");
  };
  panel.classList.add("is-hidden");
  bring("iTerm");
  for (const win of $$(".win", root)) {
    win.addEventListener("click", () => {
      clearInterval(auto);
      auto = null;
      bring(win.dataset.app);
    });
  }
  const cycle = () => {
    if (reduced() || auto) return;
    auto = setInterval(() => bring(front === "iTerm" ? "Safari" : "iTerm"), 2800);
  };
  const stop = () => { clearInterval(auto); auto = null; };
  whenSeen(root, { start: () => setTimeout(cycle, 900), pause: stop, resume: () => root.dataset.touched || cycle() });
  root.addEventListener("pointerdown", () => { root.dataset.touched = "1"; stop(); });
}

// ------------------------------------------------------------ throw it
// A small screen with the panel in a corner. Grab it anywhere and throw: it
// goes to the corner it was heading for (your hand's speed over half a
// second), flying on a spring that starts at that speed and never bounces.
// Past a side, it tucks in and leaves a tab. The app's own numbers.
const RESPONSE = 0.32;
const CARRY = 0.5;
const NAMES = { tl: "Top left", tr: "Top right", bl: "Bottom left", br: "Bottom right" };

/** The app's ThrowSpring: x(t) = (a + b t) e^(−ωt), capped so it never passes its target. */
function throwSpring(from, to, velocity) {
  const w = (2 * Math.PI) / RESPONSE;
  const cap = (e, v) => (e * v < 0 && Math.abs(v) > w * Math.abs(e) ? -w * e : v);
  const axis = (e, v) => {
    v = cap(e, v);
    const b = v + w * e;
    return (t) => {
      const d = Math.exp(-w * t);
      return [(e + b * t) * d, (b - w * (e + b * t)) * d];
    };
  };
  const ax = axis(from.x - to.x, velocity.x), ay = axis(from.y - to.y, velocity.y);
  return (t) => {
    const [x, vx] = ax(t), [y, vy] = ay(t);
    return { x: to.x + x, y: to.y + y, settled: Math.hypot(x, y) < 0.5 && Math.hypot(vx, vy) < 10 };
  };
}

function throwIt(root) {
  root.innerHTML = `<div class="stage screen">
    <div class="menubar" aria-hidden="true">
      <span class="mb-left"><b>Finder</b><span>File</span><span>Edit</span></span>
      <span class="mb-right"><span class="mb-yaap"><svg class="tsu"><use href="#tsu"/></svg><span>1</span></span><span>9:41</span></span>
    </div>
    <div class="slots" aria-hidden="true"><i data-slot="tl"></i><i data-slot="tr"></i><i data-slot="bl"></i><i data-slot="br"></i></div>
    <div class="thrown" tabindex="0" role="group" aria-roledescription="movable panel" aria-label="The panel. Arrow keys move it to another corner; past the left or right side, it tucks in.">
      <div class="thrown-card"><div class="shell"><div class="p-card">${permissionCard({ ...COMMAND, always: null })}</div></div></div>
      <div class="tab" aria-hidden="true"><svg class="tsu"><use href="#tsu"/></svg><span>1</span></div>
    </div>
    </div>
    <p class="demo-caption" aria-live="polite">Throw it to a corner, or off the side.</p>`;
  const stage = $(".stage", root);
  const thing = $(".thrown", root);
  const inner = $(".thrown-card", root);
  const slots = $(".slots", root);
  for (const button of $$("button", thing)) button.tabIndex = -1;

  const MENU = 24, M = 10, TAB = 16;
  let W = 0, H = 0, w = 0, h = 0;
  let pos = { x: 0, y: 0 };
  let corner = "tr";
  let tucked = null; // "left" | "right"
  let tuckY = 0;
  let flight = 0;

  const place = (p) => {
    pos = p;
    thing.style.transform = `translate3d(${p.x}px, ${p.y}px, 0)`;
  };
  const cornerAt = (c) => ({
    x: c[1] === "l" ? M : W - w - M,
    y: c[0] === "t" ? MENU + M : H - h - M,
  });
  const tuckedAt = (edge, y) => ({ x: edge === "right" ? W - TAB : TAB - w, y: y - h / 2 });
  const measure = () => {
    W = stage.clientWidth;
    H = stage.clientHeight;
    const width = Math.max(150, Math.min(210, W * 0.36));
    const scale = width / 340;
    inner.style.setProperty("--s", String(scale));
    w = width;
    h = inner.firstElementChild.offsetHeight * scale;
    thing.style.width = `${w}px`;
    thing.style.height = `${h}px`;
    for (const slot of $$("i", slots)) {
      const p = cornerAt(slot.dataset.slot);
      slot.style.cssText = `width:${w}px;height:${h}px;transform:translate(${p.x}px,${p.y}px)`;
    }
  };
  const settle = () => place(tucked ? tuckedAt(tucked, tuckY) : cornerAt(corner));

  const stopFlight = () => {
    cancelAnimationFrame(flight);
    flight = 0;
  };
  const fly = (to, velocity, then) => {
    stopFlight();
    if (reduced()) {
      place(to);
      animate(thing, [{ opacity: 0.4 }, { opacity: 1 }], { duration: 150 });
      return then?.();
    }
    const curve = throwSpring(pos, to, velocity);
    const start = performance.now();
    const tick = (now) => {
      const p = curve((now - start) / 1000);
      place(p.settled ? to : p);
      flight = p.settled ? 0 : requestAnimationFrame(tick);
      if (p.settled) then?.();
    };
    flight = requestAnimationFrame(tick);
  };
  const setTucked = (edge) => {
    tucked = edge;
    thing.classList.toggle("tucked", Boolean(edge));
    thing.dataset.edge = edge || "";
  };

  // Where it lands: the app's PanelPlacement.release, on this small screen.
  // The carry shrinks with the screen, so a flick feels the same.
  const release = (velocity) => {
    const scale = Math.max(0.3, W / 1440);
    const rest = { x: pos.x + w / 2 + velocity.x * CARRY * scale, y: pos.y + h / 2 + velocity.y * CARRY * scale };
    const inside = rest.x >= 0 && rest.x <= W;
    if (!inside) {
      const edge = rest.x > W ? "right" : "left";
      tuckY = Math.min(Math.max(rest.y, MENU + 30), H - 30);
      setTucked(edge);
      fly(tuckedAt(edge, tuckY), velocity);
      say(root, `<b>Tucked away.</b> Click the tab to bring it back.`);
      return;
    }
    const y = Math.min(Math.max(rest.y, MENU), H);
    corner = (y < (MENU + H) / 2 ? "t" : "b") + (rest.x < W / 2 ? "l" : "r");
    setTucked(null);
    fly(cornerAt(corner), velocity);
    say(root, `<b>${NAMES[corner]}.</b> It stays there next time.`);
  };
  const untuck = () => {
    setTucked(null);
    fly(cornerAt(corner), { x: 0, y: 0 });
    say(root, `<b>Back in the ${NAMES[corner].toLowerCase()}.</b>`);
  };

  // The drag: it follows the pointer exactly; the last 100 ms give the throw's speed.
  thing.addEventListener("pointerdown", (event) => {
    if (event.button !== 0) return;
    stopFlight();
    thing.setPointerCapture(event.pointerId);
    const start = { x: event.clientX, y: event.clientY };
    const from = { ...pos };
    const samples = [{ t: event.timeStamp, x: event.clientX, y: event.clientY }];
    let moving = false;
    const move = (e) => {
      samples.push({ t: e.timeStamp, x: e.clientX, y: e.clientY });
      while (samples.length > 2 && e.timeStamp - samples[0].t > 100) samples.shift();
      if (!moving && Math.hypot(e.clientX - start.x, e.clientY - start.y) < 3) return;
      if (!moving) {
        moving = true;
        stage.classList.add("dragging");
        if (tucked) setTucked(null);
      }
      place({ x: from.x + e.clientX - start.x, y: from.y + e.clientY - start.y });
    };
    const up = (e) => {
      thing.removeEventListener("pointermove", move);
      thing.removeEventListener("pointerup", up);
      thing.removeEventListener("pointercancel", up);
      stage.classList.remove("dragging");
      if (!moving) return tucked ? untuck() : fly(tucked ? tuckedAt(tucked, tuckY) : cornerAt(corner), { x: 0, y: 0 });
      samples.push({ t: e.timeStamp, x: e.clientX, y: e.clientY });
      while (samples.length > 2 && e.timeStamp - samples[0].t > 100) samples.shift();
      const first = samples[0], last = samples[samples.length - 1];
      const dt = (last.t - first.t) / 1000;
      release(dt > 0.01 ? { x: (last.x - first.x) / dt, y: (last.y - first.y) / dt } : { x: 0, y: 0 });
    };
    thing.addEventListener("pointermove", move);
    thing.addEventListener("pointerup", up);
    thing.addEventListener("pointercancel", up);
  });
  // The keyboard: an arrow sends it to the next corner that way; past a side, it tucks.
  thing.addEventListener("keydown", (event) => {
    const dir = { ArrowLeft: "l", ArrowRight: "r", ArrowUp: "t", ArrowDown: "b" }[event.key];
    if (tucked && (event.key === "Enter" || event.key === " " || dir)) {
      event.preventDefault();
      return untuck();
    }
    if (!dir) return;
    event.preventDefault();
    if ((dir === "l" || dir === "r") && corner[1] === dir) {
      setTucked(dir === "l" ? "left" : "right");
      tuckY = pos.y + h / 2;
      fly(tuckedAt(tucked, tuckY), { x: 0, y: 0 });
      say(root, `<b>Tucked away.</b> Press an arrow key to bring it back.`);
      return;
    }
    corner = dir === "t" || dir === "b" ? dir + corner[1] : corner[0] + dir;
    fly(cornerAt(corner), { x: 0, y: 0 });
    say(root, `<b>${NAMES[corner]}.</b>`);
  });

  const layout = () => {
    stopFlight();
    measure();
    settle();
  };
  new ResizeObserver(layout).observe(stage);
  layout();
}

// ------------------------------------------------------------ never answers for you
// A card arrives and its buttons sleep for 0.4 s (in slow motion, 2 s): a
// click meant for something else can't land on Allow. "Always allow" takes
// a tick and a click.
function sleep(root) {
  root.innerHTML = `<div class="stage plain">
    ${panelMarkup(COMMAND)}
    </div>
    <div class="demo-controls">
      <label class="toggle"><input type="checkbox" data-slow> Slow motion</label>
      ${replayButton("Send another", "data-again")}
    </div>
    <p class="demo-caption" aria-live="polite"></p>`;
  drawIcons(root);
  const panel = $(".demo-panel", root);
  const card = $(".p-card", root);
  let asleep = true;
  let timer = null;
  const slow = () => $("[data-slow]", root).checked;

  const arrive = () => {
    clearTimeout(timer);
    card.innerHTML = permissionCard(COMMAND);
    asleep = true;
    panel.classList.add("asleep");
    const delay = slow() ? ARM_DELAY * 5 : ARM_DELAY;
    appear(panel);
    // Allow fills as it wakes: the 0.4 s you can see.
    const allow = $("[data-act=allow]", root);
    allow.insertAdjacentHTML("beforeend", `<span class="wake-fill" aria-hidden="true"></span>`);
    animate($(".wake-fill", allow), [{ transform: "scaleX(0)" }, { transform: "scaleX(1)" }], { duration: delay, easing: "linear", fill: "forwards" });
    say(root, `A new request. Try clicking Allow <b>right away</b>.`);
    timer = setTimeout(() => {
      asleep = false;
      panel.classList.remove("asleep");
      const fill = $(".wake-fill", root);
      if (fill) animate(fill, [{ opacity: 1 }, { opacity: 0 }], { duration: 160, fill: "forwards" });
      if (!root.dataset.answered) say(root, "<b>Ready.</b> Now your click counts.");
    }, delay);
    root.dataset.answered = "";
  };
  root.addEventListener("change", (event) => {
    if (event.target.matches("[data-always]")) $("[data-act=allow]", root).classList.toggle("alt", event.target.checked);
  });
  root.addEventListener("click", (event) => {
    if (event.target.closest("[data-again]")) return arrive();
    const act = event.target.closest("[data-act]");
    if (!act) return;
    if (asleep) {
      say(root, "<b>Too soon.</b> That click didn't count.");
      return;
    }
    root.dataset.answered = "1";
    const always = $("[data-always]", root)?.checked;
    const words = {
      allow: always ? "<b>Always allowed</b> in this project." : "<b>Allowed.</b>",
      deny: "<b>Denied.</b>",
      claude: "<b>Handed back</b> to Claude.",
    }[act.dataset.act];
    say(root, words);
    asleep = true;
    leave(panel).finished.then(() => { timer = setTimeout(arrive, 900); });
  });
  root.addEventListener("click", (event) => event.target.matches("[data-slow]") && arrive());
  whenSeen(root, { start: arrive });
}

// ------------------------------------------------------------ first answer wins
// Claude's own prompt in the terminal and the card in the panel, at the same
// time. Answer either one; the other goes away by itself.
function first(root) {
  root.innerHTML = `<div class="stage split">
    <div class="terminal" role="group" aria-label="Claude's own prompt, in iTerm">
      <div class="win-bar"><i></i><i></i><i></i><span>iTerm · ~/web-app</span></div>
      <div class="terminal-text" data-term></div>
    </div>
    <div class="first-side">${panelMarkup(COMMAND)}</div>
    </div>
    <div class="demo-controls">${replayButton("Ask again", "data-again hidden")}</div>
    <p class="demo-caption" aria-live="polite"></p>`;
  drawIcons(root);
  const term = $("[data-term]", root);
  const panel = $(".demo-panel", root);
  let open = false;

  const ask = () => {
    term.innerHTML = `<span class="dim">› add retries and run the tests</span>
<span class="ok">●</span> Bash(npm test -- --runInBand)
<span class="dim">  Run the test suite, one file at a time</span>

Do you want to proceed?
<button type="button" data-term-answer="yes">❯ 1. Yes</button><button type="button" data-term-answer="always">&nbsp; 2. Yes, and don't ask again for this command</button><button type="button" data-term-answer="no">&nbsp; 3. No</button>`;
    $(".p-card", root).innerHTML = permissionCard(COMMAND);
    panel.classList.remove("is-hidden");
    appear(panel);
    open = true;
    $("[data-again]", root).hidden = true;
    say(root, "<b>Answer either one.</b>");
  };
  const settle = (where, what) => {
    if (!open) return;
    open = false;
    const allowed = what !== "no" && what !== "deny";
    term.innerHTML = `<span class="dim">› add retries and run the tests</span>
<span class="ok">●</span> Bash(npm test -- --runInBand)
<span class="dim">  ⎿ ${allowed ? (where === "yaap" ? "Allowed in Yaap" : "Allowed") : "Denied"}</span>

${allowed ? `<span class="ok">●</span> Running the tests…` : `<span class="dim">● Claude tries another way…</span>`}`;
    if (!reduced()) animate(term, [{ opacity: 0.4 }, { opacity: 1 }], { duration: 160 });
    if (where === "yaap") {
      leave(panel).finished.then(() => panel.classList.add("is-hidden"));
      say(root, `<b>Answered here.</b> Claude's prompt closed.`);
    } else {
      animate(panel, [{ opacity: 1 }, { opacity: 0 }], { duration: 120, fill: "forwards" }).finished.then(() => panel.classList.add("is-hidden"));
      say(root, `<b>Answered in iTerm.</b> The card closed itself.`);
    }
    $("[data-again]", root).hidden = false;
  };
  root.addEventListener("click", (event) => {
    if (event.target.closest("[data-again]")) return ask();
    const inTerm = event.target.closest("[data-term-answer]");
    if (inTerm) return settle("term", inTerm.dataset.termAnswer);
    const act = event.target.closest("[data-act]");
    if (!act || !open) return;
    if (act.dataset.act === "claude") {
      // Handed back: the card goes, Claude's own prompt stays.
      leave(panel).finished.then(() => panel.classList.add("is-hidden"));
      say(root, "<b>Handed back to iTerm.</b>");
      return;
    }
    settle("yaap", act.dataset.act);
  });
  whenSeen(root, { start: ask });
}

// ------------------------------------------------------------ hold ⌘
// With the panel focused, Return is the blue button and Escape is "Answer
// in …". Holding ⌘ alone for 0.3 s shows them, in chips over the buttons.
function keys(root) {
  root.innerHTML = `<div class="stage plain">
    ${panelMarkup({ ...COMMAND, always: null })}
    </div>
    <div class="demo-controls only-touch"><button class="link-button" type="button" data-show aria-pressed="false">Show the keys</button></div>
    <p class="demo-caption" aria-live="polite"></p>`;
  const panel = $(".demo-panel", root);
  panel.tabIndex = 0;
  panel.setAttribute("aria-label", "A Yaap panel to try the keys on");
  const mod = isMac ? "⌘" : "Ctrl";
  let soon = null;
  const hint = () => say(root, panel.contains(document.activeElement)
    ? `<b>Hold ${mod}</b> to see the keys.`
    : `<b>Click the card</b>, then hold ${mod}.`);
  const hide = () => { clearTimeout(soon); panel.classList.remove("keys"); };
  hint();
  panel.addEventListener("focusin", hint);
  panel.addEventListener("focusout", (event) => { if (!panel.contains(event.relatedTarget)) { hide(); hint(); } });
  panel.addEventListener("keydown", (event) => {
    const modifier = isMac ? event.key === "Meta" : event.key === "Control";
    if (modifier && !event.shiftKey && !event.altKey) {
      if (!event.repeat) { clearTimeout(soon); soon = setTimeout(() => panel.classList.add("keys"), 300); }
      return;
    }
    hide();
    const act = event.key === "Enter" ? "allow" : event.key === "Escape" ? "claude" : null;
    if (!act) return;
    event.preventDefault();
    answer(act);
  });
  panel.addEventListener("keyup", hide);
  const answer = (act) => {
    say(root, act === "allow" ? "<b>Allowed</b> with Return." : "<b>Handed back</b> with Escape.");
    const focused = panel.contains(document.activeElement);
    leave(panel).finished.then(() => setTimeout(() => {
      $(".p-card", root).innerHTML = permissionCard({ ...COMMAND, always: null });
      appear(panel);
      if (focused) panel.focus({ preventScroll: true });
    }, 600));
  };
  root.addEventListener("click", (event) => {
    const act = event.target.closest("[data-act]");
    if (act) answer(act.dataset.act);
    const show = event.target.closest("[data-show]");
    if (show) {
      const on = !panel.classList.contains("keys");
      panel.classList.toggle("keys", on);
      show.setAttribute("aria-pressed", String(on));
    }
  });
}

// ------------------------------------------------------------ what you approve
// One card per kind of request: the exact command, the changed words in an
// edit, a plan, a question, the address, a search, a file outside the
// project, a notebook cell, the tool and its input. Changing kind crossfades
// the card with a little blur while its height follows.
const KINDS = [
  { id: "command", name: "Command", icon: "SquareTerminal", note: "The full command, and why Claude wants it.", card: COMMAND },
  {
    id: "edit", name: "Edit", icon: "FileDiff", note: "The file and the words that change.",
    card: {
      kind: "edit", project: "web-app", branch: "main", app: "iTerm", icon: "term", session: "Add retries to the API client",
      file: "api.ts", path: "~/web-app/src/api.ts",
      old: ["  const retries = 1", "  return fetchJSON(url)"],
      new: ["  const retries = 3", "  const backoffMs = 250", "  return withRetry(() => fetchJSON(url), { retries, backoffMs })"],
    },
  },
  {
    id: "plan", name: "Plan", icon: "ClipboardText", note: "Claude's plan, to approve or keep working on.",
    card: {
      kind: "plan", project: "web-app", branch: "main", app: "Claude", icon: "desk", session: "Add retries to the API client",
      title: "Retry failed API calls",
      plan: [
        "## Steps",
        "1. Wrap `fetchJSON` in `withRetry`, 3 tries with backoff.",
        "2. Retry only on network errors and 5xx answers.",
        "3. Test a flaky server with `msw`.",
      ],
    },
  },
  { id: "question", name: "Question", icon: "ListChecks", note: "Claude's questions, one at a time." },
  {
    id: "fetch", name: "Web", icon: "Globe", note: "The web address Claude wants to read.",
    card: {
      kind: "fetch", project: "docs", app: "Claude", icon: "desk", session: "Update the getting-started guide",
      title: "Read the release notes for Node 22", url: "https://nodejs.org/en/blog/release/v22.0.0", always: "domain:nodejs.org",
    },
  },
  {
    id: "search", name: "Search", icon: "Search", note: "What Claude wants to search the web for.",
    card: {
      kind: "search", project: "docs", app: "Claude", icon: "desk", session: "Update the getting-started guide",
      query: "Node 22 fetch timeout default", alwaysHtml: "web searches in this project",
    },
  },
  {
    id: "read", name: "Read", icon: "FileText", note: "A file outside the project.",
    card: {
      kind: "read", project: "web-app", branch: "main", app: "iTerm", icon: "term", session: "Fix the local HTTPS setup",
      file: "hosts", path: "/etc/hosts", alwaysHtml: "reading anything in <code>/etc</code> for this session",
    },
  },
  {
    id: "notebook", name: "Notebook", icon: "Notebook", note: "The cell and its new code.",
    card: {
      kind: "notebook", project: "analysis", app: "VS Code", icon: "term", session: "Clean the sales data",
      file: "sales.ipynb", path: "~/analysis/sales.ipynb", cell: "cell-3",
      source: ["df = df.dropna(subset=[\"amount\"])", "df[\"month\"] = df.date.dt.month  # for the chart", "df.groupby(\"month\").amount.sum()"],
    },
  },
  {
    id: "mcp", name: "MCP", icon: "Plug", note: "The tool and everything it gets.",
    card: {
      kind: "mcp", project: "web-app", branch: "main", app: "Claude", icon: "desk", session: "Triage the flaky test",
      server: "github", tool: "create_issue", title: "Open an issue about the flaky test",
      input: { owner: "you", repo: "web-app", title: "api.test.ts times out on CI", labels: ["flaky"] },
    },
  },
];

function questionCard() {
  const options = [["SQLite", "One file, nothing to run"], ["Postgres", "A server, for many users"], ["Plain files", "Markdown in a folder"]];
  return strip({ project: "notes", app: "Claude", icon: "desk", session: "Plan the notes app" }) + `<div class="p-body">
    <div><div class="p-kindrow"><span class="p-kind">Question 1 of 3</span><span class="segs" aria-hidden="true"><i class="now"></i><i></i><i></i></span></div>
    <div class="p-title">Where should the notes app keep its data?</div></div>
    <div class="q-opts" role="radiogroup" aria-label="Where should the notes app keep its data?">${options.map(([l, d], j) => `<button class="q-opt" type="button" role="radio" aria-checked="${j === 0}"><span class="mark radio" aria-hidden="true"></span><span class="q-label"><span class="l">${l}</span> <span class="d">${d}</span></span><span class="kbd num" aria-hidden="true">${j + 1}</span></button>`).join("")}
      <div class="q-opt other"><span class="mark radio" aria-hidden="true"></span><span class="q-label d">Other answer</span></div></div>
  </div><div class="p-actions">
    <button class="p-btn quiet" type="button">Answer in Claude ${ARROW}</button><span class="spacer"></span>
    <button class="p-btn primary narrow" type="button">${swap("Next", "Send")}</button>
  </div>`;
}

function kinds(root) {
  root.innerHTML = `
    <div class="kind-tabs" role="tablist" aria-label="Kinds of request">
      ${KINDS.map((k, i) => `<button class="kind-tab" type="button" role="tab" id="kind-${k.id}" aria-controls="kind-panel" aria-selected="${i === 0}" tabindex="${i === 0 ? 0 : -1}" data-kind="${i}"><svg data-icon="${k.icon}"></svg><span>${k.name}</span></button>`).join("")}
    </div>
    <div class="kind-stage" id="kind-panel" role="tabpanel" aria-labelledby="kind-command">
      <div class="panel demo-panel kind-panel"><div class="shell"><div class="p-card"></div></div></div>
    </div>
    <p class="demo-caption kind-note" aria-live="polite"></p>`;
  for (const svg of $$("svg[data-icon]", root)) icon(svg, svg.dataset.icon);
  const shell = $(".shell", root);
  const card = $(".p-card", root);
  const markup = (k) => (k.card ? permissionCard(k.card) : questionCard());
  let current = 0;
  card.innerHTML = markup(KINDS[0]);
  for (const b of $$("button", card)) b.tabIndex = -1;
  say(root, KINDS[0].note);

  const select = (i, focus) => {
    if (i === current) return;
    current = i;
    const tabs = $$(".kind-tab", root);
    tabs.forEach((t, j) => {
      t.setAttribute("aria-selected", String(j === i));
      t.tabIndex = j === i ? 0 : -1;
    });
    if (focus) tabs[i].focus();
    $(".kind-stage", root).setAttribute("aria-labelledby", tabs[i].id);
    say(root, KINDS[i].note);
    const from = shell.getBoundingClientRect().height;
    card.innerHTML = markup(KINDS[i]);
    for (const b of $$("button", card)) b.tabIndex = -1;
    if (reduced()) return animate(card, [{ opacity: 0 }, { opacity: 1 }], { duration: 150 });
    const to = card.offsetHeight;
    animate(shell, [{ height: `${from}px` }, { height: `${to}px` }], { duration: 220 });
    animate(card, [{ opacity: 0, filter: "blur(2px)" }, { opacity: 1, filter: "blur(0)" }], { duration: 180 });
  };
  root.addEventListener("click", (event) => {
    const tab = event.target.closest(".kind-tab");
    if (tab) select(Number(tab.dataset.kind));
  });
  $(".kind-tabs", root).addEventListener("keydown", (event) => {
    const step = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[event.key];
    if (event.key === "Home" || event.key === "End") {
      event.preventDefault();
      return select(event.key === "Home" ? 0 : KINDS.length - 1, true);
    }
    if (!step) return;
    event.preventDefault();
    select((current + step + KINDS.length) % KINDS.length, true);
  });
}

const DEMOS = { waits, throw: throwIt, sleep, first, keys, kinds };
for (const root of $$("[data-demo]")) DEMOS[root.dataset.demo]?.(root);
