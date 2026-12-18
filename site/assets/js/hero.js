// The hero's panel: the working prototype of the Graphite panel in
// design/README.md, with its timings and rules. The app follows it.
import { $, $$, animate, reduced, isMac, drawIcons, replayButton, face } from "./common.js";
import { esc, ARROW, CHIP, swap, strip, permissionBody, permissionFooter } from "./card.js";

// The working prototype of the Graphite panel in design/README.md, with its
// timings and rules: three bands (who is asking, what Claude wants, your
// answer), buttons that wake up 0.4 s after a card reaches the front, one
// question at a time, keys that act at once, and nothing that moves under
// the cursor. The apps follow it.

const ARM_DELAY = 400;
const AUTO_ADVANCE = 150;

const CARDS = [
  {
    kind: "command", project: "web-app", branch: "main", app: "iTerm", icon: "term",
    session: "Add retries to the API client",
    label: "Bash command", title: "Run the test suite, one file at a time",
    command: "npm test -- --runInBand",
    always: "npm test -- --runInBand",
    said: {
      allow: "<b>Allowed.</b> Claude runs the tests.",
      always: "<b>Always allowed</b> in this project.",
      deny: "<b>Denied.</b> Claude tries another way.",
      claude: "<b>Handed back</b> to iTerm.",
    },
  },
  {
    kind: "edit", project: "web-app", branch: "main", app: "iTerm", icon: "term",
    session: "Add retries to the API client",
    file: "api.ts", path: "~/web-app/src/api.ts",
    old: ["  const retries = 1", "  return fetchJSON(url)"],
    new: ["  const retries = 3", "  const backoffMs = 250", "  return withRetry(() => fetchJSON(url), { retries, backoffMs })"],
    said: {
      allow: "<b>Allowed.</b> The edit goes in.",
      deny: "<b>Denied.</b> The file stays as it was.",
      claude: "<b>Handed back</b> to iTerm.",
    },
  },
  {
    kind: "questions", project: "notes", app: "Claude", icon: "desk",
    session: "Plan the notes app",
    questions: [
      {
        text: "Where should the notes app keep its data?", header: "Storage",
        options: [
          { label: "SQLite", detail: "One file, nothing to run" },
          { label: "Postgres", detail: "A server, for many users" },
          { label: "Plain files", detail: "Markdown in a folder" },
        ],
      },
      {
        text: "Which devices should it sync to?", header: "Sync", multi: true,
        options: [{ label: "Mac" }, { label: "iPhone", detail: "Needs the iOS app" }, { label: "Web" }],
      },
      {
        text: "What should we call it?", header: "Name",
        options: [{ label: "Notes" }, { label: "Jot" }, { label: "Margin" }],
      },
    ],
    said: {
      send: (answers) => `<b>Sent:</b> ${answers.map((a) => esc(a)).join(", ")}.`,
      claude: "<b>Handed back</b> to the Claude app.",
    },
  },
];

const TRY = "Try it: answer the cards.";
const DONE = `All done. ${replayButton("Replay", "data-replay")}`;

const panel = $("#panel");
const stack = $("#stack");
const shell = $("#shell");
const card = $("#card");
const statusLine = $("#status");
const mbCount = $("#mb-count");
const menuFace = $(".mb-yaap svg.tsu"); // the ツ in the menu bar: it reacts

let queue = []; // the cards waiting, front first
let arrived = 0; // how many of CARDS have arrived
let armed = false;
let armTimer = null;
let busy = false;
let viaKey = false; // the action came from the keyboard: it acts at once
let q = null; // the front question card's state
let timers = [];

// ---------- the queue

function start() {
  for (const t of timers) clearTimeout(t);
  queue = [];
  arrived = 0;
  q = null;
  panel.classList.add("is-hidden");
  setDepth();
  setMenuCount();
  say("Claude is working…");
  face(menuFace, "sleep"); // nothing to answer yet
  timers = [500, 1300, 1900].map((ms) => setTimeout(arrive, ms));
}

// A request arrives. The first one brings the panel; later ones join the
// stack behind it, and the front card doesn't move.
function arrive() {
  if (arrived >= CARDS.length) return;
  queue.push(CARDS[arrived++]);
  setMenuCount();
  face(menuFace, "sleep", false);
  face(menuFace, "alert"); // a request: it perks up
  if (queue.length === 1) {
    renderFront();
    setDepth();
    showPanel();
    arm();
    say(TRY);
  } else {
    setDepth();
    setCount(queue.length);
  }
}

function setDepth() {
  stack.dataset.depth = String(Math.max(0, Math.min(queue.length - 1, 2)));
}

function setMenuCount() {
  mbCount.textContent = queue.length ? String(queue.length) : "";
}

// "1/3" at the right of the strip: the total rolls up or down.
function setCount(total) {
  const count = $(".count", card);
  if (!count) return;
  const number = $(".count-n", count);
  const before = Number(number.textContent) || 0;
  count.hidden = total <= 1;
  count.setAttribute("aria-label", `First of ${total} waiting`);
  if (total === before) return;
  number.textContent = String(total);
  if (!reduced() && !count.hidden && before > 1) {
    const from = total > before ? "40%" : "-40%";
    animate(number, [{ transform: `translateY(${from})`, opacity: 0 }, { transform: "none", opacity: 1 }], { duration: 160 });
  }
}

// The line under the desktop crossfades with a little blur.
function say(html) {
  if (statusLine.innerHTML === html) return;
  statusLine.innerHTML = html;
  drawIcons(statusLine);
  if (!reduced()) animate(statusLine, [{ opacity: 0, filter: "blur(2px)" }, { opacity: 1, filter: "blur(0)" }], { duration: 180 });
}

// ---------- the panel

function showPanel() {
  panel.classList.remove("is-hidden");
  fit(true);
  if (reduced()) animate(panel, [{ opacity: 0 }, { opacity: 1 }], { duration: 150 });
  else animate(panel, [{ opacity: 0, transform: "translateY(-8px) scale(.98)" }, { opacity: 1, transform: "none" }], { duration: 200 });
}

async function hidePanel() {
  if (panel.contains(document.activeElement)) document.activeElement.blur();
  await animate(panel, [{ opacity: 1 }, { opacity: 0 }], { duration: 120 }).finished;
  panel.classList.add("is-hidden");
}

// The panel follows its content's height (the app's window does the same).
function fit(instant) {
  if (instant) shell.style.transition = "none";
  shell.style.height = card.offsetHeight + "px";
  if (instant) {
    void shell.offsetHeight;
    shell.style.transition = "";
  }
}

// Buttons wake up 0.4 s after a card reaches the front.
function arm() {
  armed = false;
  clearTimeout(armTimer);
  syncArmed();
  armTimer = setTimeout(() => {
    armed = true;
    syncArmed();
  }, ARM_DELAY);
}

function syncArmed() {
  for (const el of $$(".armable", card)) el.disabled = !armed;
  if (q) syncQuestions();
}

// The front card is answered: it leaves upward, and the next one rises from
// where it was waiting in the stack.
async function leaveFront() {
  busy = true;
  armed = false;
  clearTimeout(armTimer);
  const out = reduced()
    ? animate(shell, [{ opacity: 1 }, { opacity: 0 }], { duration: 100, fill: "forwards" })
    : animate(shell, [{ opacity: 1, transform: "none" }, { opacity: 0, transform: "translateY(-6px) scale(.98)" }], { duration: 140, fill: "forwards" });
  await out.finished;
  queue.shift();
  q = null;
  setMenuCount();
  if (!queue.length) {
    await hidePanel();
    out.cancel();
    setDepth();
    busy = false;
    say(DONE);
    // All answered: the menu bar's ツ smiles, then dozes off again.
    face(menuFace, "happy");
    setTimeout(() => face(menuFace, "sleep"), 1400);
    return;
  }
  renderFront();
  setDepth();
  out.cancel();
  fit(false);
  if (reduced()) {
    animate(shell, [{ opacity: 0 }, { opacity: 1 }], { duration: 150 });
  } else {
    animate(shell, [{ transform: "translateY(7px) scale(.96)" }, { transform: "none" }], { duration: 220 });
    animate(card, [{ opacity: 0 }, { opacity: 1 }], { duration: 160, delay: 40, fill: "backwards" });
  }
  arm();
  busy = false;
}

// ---------- the cards: three bands

function renderFront() {
  const c = queue[0];
  const focused = panel.contains(document.activeElement);
  card.innerHTML = strip(c, queue.length) + body(c) + footer(c);
  q = c.kind === "questions" ? newQuestions(c) : null;
  if (q) syncQuestions();
  // The panel keeps the keyboard from card to card, as the app's panel does.
  if (focused && !panel.contains(document.activeElement)) panel.focus({ preventScroll: true });
}

// Band 2: what Claude wants, in its own words first.
function body(c) {
  return c.kind === "questions" ? `<div class="p-body">${questionsBody(c)}</div>` : permissionBody(c);
}

// Band 3: your answer. No key glyphs in buttons: Return is the blue button,
// Escape is "Answer in …", as everywhere on the platform. Holding ⌘ shows
// them in chips.
function footer(c) {
  if (c.kind !== "questions") return permissionFooter(c);
  const several = c.questions.length > 1;
  return `<div class="p-actions">
    <button class="p-btn quiet armable" type="button" data-act="claude" title="Escape">Answer in ${esc(c.app)} ${ARROW}${CHIP.escape}</button>
    <span class="spacer"></span>
    ${several ? `<button class="p-btn" type="button" data-act="back" title="Left arrow">Back${CHIP.left}</button>` : ""}
    <button class="p-btn primary narrow armable" type="button" data-act="primary" title="Return">${several ? swap("Next", "Send") : "Send"}${CHIP.enter}</button>
  </div>`;
}

// ---------- questions: one at a time

function questionsBody(c) {
  const n = c.questions.length;
  const steps = c.questions.map((x, i) => questionStep(x, i, n)).join("") + (n > 1 ? reviewStep(c) : "");
  return `<div class="q-steps">${steps}</div>`;
}

// The progress at the right of the label line: done, now, to come.
function segments(n, now) {
  if (n < 2) return "";
  const segs = Array.from({ length: n }, (_, j) => `<i class="${j < now ? "done" : j === now ? "now" : ""}"></i>`).join("");
  return `<span class="segs" aria-hidden="true">${segs}</span>`;
}

function questionStep(x, i, n) {
  const role = x.multi ? "checkbox" : "radio";
  const mark = `<span class="mark ${x.multi ? "check" : "radio"}" aria-hidden="true"></span>`;
  const options = x.options.map((o, j) => `<button class="q-opt" type="button" role="${role}" aria-checked="false" data-q="${i}" data-opt="${j}">
      ${mark}<span class="q-label"><span class="l">${esc(o.label)}</span>${o.detail ? ` <span class="d">${esc(o.detail)}</span>` : ""}</span><span class="kbd num" aria-hidden="true">${j + 1}</span>
    </button>`).join("");
  const other = `<div class="q-opt other" data-q="${i}">${mark}<input type="text" placeholder="Other answer" aria-label="Other answer" data-q="${i}" autocomplete="off" spellcheck="false"></div>`;
  const label = n > 1 ? `Question ${i + 1} of ${n}` : "Question";
  return `<section class="q-step" data-step="${i}" aria-label="${label}">
    <div><div class="p-kindrow"><span class="p-kind">${label}${x.multi ? " · choose any" : ""}</span>${segments(n, i)}</div>
    <div class="p-title">${esc(x.text)}</div></div>
    <div class="q-opts" role="${x.multi ? "group" : "radiogroup"}" aria-label="${esc(x.text)}">${options}${other}</div>
  </section>`;
}

function reviewStep(c) {
  const n = c.questions.length;
  const rows = c.questions.map((x, i) => `<button class="review-row" type="button" data-goto="${i}">
      <span class="rv-q">${esc(x.header)}</span><span class="rv-a" data-answer="${i}"></span><span class="rv-edit">Change</span>
    </button>`).join("");
  return `<section class="q-step" data-step="${n}" aria-label="Review your answers">
    <div><div class="p-kindrow"><span class="p-kind">Review</span>${segments(n, n)}</div>
    <div class="p-title">Send these answers to Claude?</div></div>
    <div class="review-rows">${rows}</div>
  </section>`;
}

function newQuestions(c) {
  const n = c.questions.length;
  return { c, n, step: 0, auto: null, a: c.questions.map((x) => ({ pick: x.multi ? new Set() : null, other: "", otherOn: false })) };
}

function answer(i) {
  const x = q.c.questions[i], s = q.a[i], other = s.other.trim();
  if (x.multi) return [...x.options.map((o) => o.label).filter((l) => s.pick.has(l)), ...(other ? [other] : [])].join(", ");
  return s.otherOn ? other : s.pick || "";
}

const reviewing = () => q.n > 1 && q.step === q.n;
const ready = () => (q.n === 1 || reviewing() ? q.c.questions.every((_, i) => answer(i)) : Boolean(answer(q.step)));

function syncQuestions() {
  if (!q) return;
  for (const step of $$(".q-step", card)) step.classList.toggle("current", Number(step.dataset.step) === q.step);
  q.c.questions.forEach((x, i) => {
    const s = q.a[i];
    for (const opt of $$(`.q-opt[data-q="${i}"][data-opt]`, card)) {
      const label = x.options[Number(opt.dataset.opt)].label;
      opt.setAttribute("aria-checked", String(x.multi ? s.pick.has(label) : !s.otherOn && s.pick === label));
    }
    const other = $(`.q-opt.other[data-q="${i}"]`, card);
    other.classList.toggle("on", x.multi ? Boolean(s.other.trim()) : s.otherOn);
    const shown = $(`[data-answer="${i}"]`, card);
    if (shown) shown.textContent = answer(i) || "Not answered";
  });
  const back = $("[data-act=back]", card);
  if (back) back.classList.toggle("unseen", q.step === 0);
  const primary = $("[data-act=primary]", card);
  primary.classList.toggle("alt", reviewing());
  primary.setAttribute("aria-label", q.n === 1 || reviewing() ? "Send" : "Next");
  primary.disabled = !armed || !ready();
}

// Moves between steps: the new one comes from the side you're heading to.
// By key, it changes at once.
function goTo(target, direction) {
  clearTimeout(q.auto);
  const last = q.n > 1 ? q.n : 0; // the review, when there is one
  if (target === q.step || target < 0 || target > last) return;
  const from = $(`.q-step[data-step="${q.step}"]`, card);
  const to = $(`.q-step[data-step="${target}"]`, card);
  if (from.contains(document.activeElement)) panel.focus({ preventScroll: true });
  q.step = target;
  syncQuestions();
  if (viaKey) return;
  if (reduced()) {
    animate(to, [{ opacity: 0 }, { opacity: 1 }], { duration: 120 });
    return;
  }
  from.classList.add("leaving");
  animate(from, [{ opacity: 1 }, { opacity: 0 }], { duration: 120 }).finished.then(() => from.classList.remove("leaving"));
  animate(to, [{ opacity: 0, transform: `translateX(${direction * 16}px)` }, { opacity: 1, transform: "none" }], { duration: 200 });
}

function pick(i, j) {
  if (!q || i !== q.step) return;
  const x = q.c.questions[i], s = q.a[i];
  const label = x.options[j].label;
  if (x.multi) {
    if (s.pick.has(label)) s.pick.delete(label);
    else s.pick.add(label);
  } else {
    s.pick = label;
    s.otherOn = false;
  }
  syncQuestions();
  // A single choice moves on by itself, a beat later so you see it land.
  if (!x.multi && q.n > 1) {
    const key = viaKey;
    clearTimeout(q.auto);
    q.auto = setTimeout(() => {
      viaKey = key;
      goTo(i + 1, 1);
      viaKey = false;
    }, key ? 0 : AUTO_ADVANCE);
  }
}

function pickOther(i) {
  const s = q.a[i];
  if (!q.c.questions[i].multi) { s.otherOn = true; s.pick = null; }
  syncQuestions();
}

function typeOther(i, value) {
  const s = q.a[i];
  s.other = value;
  if (!q.c.questions[i].multi && value.trim()) { s.otherOn = true; s.pick = null; }
  syncQuestions();
}

function questionPrimary() {
  if (!ready()) return;
  if (q.n > 1 && !reviewing()) return goTo(q.step + 1, 1);
  done(q.c.said.send(q.c.questions.map((_, i) => answer(i))));
}

// ---------- answering

function act(what) {
  const c = queue[0];
  if (!c || busy) return;
  if (what === "back") return q && goTo(q.step - 1, -1);
  if (!armed) return;
  if (what === "primary") return questionPrimary();
  if (what === "allow") return done($("[data-always]", card)?.checked ? c.said.always : c.said.allow);
  if (what === "deny" || what === "claude") return done(c.said[what]);
}

function done(message) {
  say(message);
  leaveFront();
}

// Keys act at once: no transitions for one frame.
function byKey(run) {
  viaKey = true;
  card.classList.add("instant");
  try {
    run();
  } finally {
    viaKey = false;
    requestAnimationFrame(() => requestAnimationFrame(() => card.classList.remove("instant")));
  }
}

card.addEventListener("click", (event) => {
  const opt = event.target.closest(".q-opt[data-opt]");
  if (opt) return pick(Number(opt.dataset.q), Number(opt.dataset.opt));
  const other = event.target.closest(".q-opt.other");
  if (other) {
    const input = $("input", other);
    if (event.target !== input) input.focus();
    return pickOther(Number(other.dataset.q));
  }
  const row = event.target.closest("[data-goto]");
  if (row) return goTo(Number(row.dataset.goto), -1);
  const button = event.target.closest("[data-act]");
  if (button && !button.disabled) act(button.dataset.act);
});

card.addEventListener("input", (event) => {
  if (q && event.target.matches("input[type=text]")) typeOther(Number(event.target.dataset.q), event.target.value);
});

card.addEventListener("change", (event) => {
  if (!event.target.matches("[data-always]")) return;
  $("[data-act=allow]", card).classList.toggle("alt", event.target.checked);
});

// Keys work only while the panel has focus, as in the app: Return answers or
// moves on, Escape hands the request back to Claude, 1–9 pick an option and
// ← goes back. A focused button keeps its own Return and Space.
panel.addEventListener("keydown", (event) => {
  if (!queue.length || event.isComposing) return;
  const typing = event.target.matches("input[type=text]");
  if (event.key === "Escape") {
    event.preventDefault();
    return byKey(() => act("claude"));
  }
  if (event.key === "Enter") {
    if (event.target.closest("button, label")) return;
    const primary = $("[data-act=primary], [data-act=allow]", card);
    if (primary && !primary.disabled) {
      event.preventDefault();
      byKey(() => act(primary.dataset.act));
    }
    return;
  }
  if (typing || !q || event.metaKey || event.ctrlKey || event.altKey) return;
  if (/^[1-9]$/.test(event.key) && !reviewing()) {
    const j = Number(event.key) - 1;
    if (j < q.c.questions[q.step].options.length) {
      event.preventDefault();
      byKey(() => pick(q.step, j));
    }
  } else if (event.key === "ArrowLeft" && q.step > 0) {
    event.preventDefault();
    byKey(() => goTo(q.step - 1, -1));
  }
});

statusLine.addEventListener("click", (event) => {
  if (event.target.closest("[data-replay]")) start();
});

// Hold ⌘ (Ctrl elsewhere) alone for 0.3 s while the panel has focus: each
// button shows its key. Anything else hides them at once.
let keysSoon = null;
const hideKeys = () => {
  clearTimeout(keysSoon);
  panel.classList.remove("keys");
};
panel.addEventListener("keydown", (event) => {
  const modifier = isMac ? event.key === "Meta" : event.key === "Control";
  if (!modifier || event.shiftKey || event.altKey) return hideKeys();
  if (event.repeat) return;
  clearTimeout(keysSoon);
  keysSoon = setTimeout(() => panel.classList.add("keys"), 300);
});
panel.addEventListener("keyup", hideKeys);
panel.addEventListener("focusout", (event) => !panel.contains(event.relatedTarget) && hideKeys());
addEventListener("blur", hideKeys);

addEventListener("resize", () => queue.length && fit(true));
start();
