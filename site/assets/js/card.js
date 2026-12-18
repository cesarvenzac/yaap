// The Graphite card, as markup: three bands (who is asking and from where,
// what Claude wants, your answer), as design/README.md describes and the
// app draws them. The hero's panel and the tour's demos share it.

export function esc(s) {
  return String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
}

export const ARROW = `<svg width="10" height="10" viewBox="0 0 10 10" aria-hidden="true"><path d="M3 7l4-4M3.6 3H7v3.4" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round"/></svg>`;
const BRANCH = `<svg viewBox="0 0 12 12" aria-hidden="true"><circle cx="3.5" cy="2.8" r="1.4" fill="none" stroke="currentColor" stroke-width="1.1"/><circle cx="3.5" cy="9.2" r="1.4" fill="none" stroke="currentColor" stroke-width="1.1"/><circle cx="8.6" cy="4.2" r="1.4" fill="none" stroke="currentColor" stroke-width="1.1"/><path d="M3.5 4.2v3.6M8.6 5.6c0 1.8-1.6 2.2-5.1 2.4" fill="none" stroke="currentColor" stroke-width="1.1"/></svg>`;

// The keys' chips (design/README.md, Keys): ↩ and ← as the system draws
// them, Escape spelled out.
const RETURN = `<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M20 4v7a4 4 0 0 1-4 4H4" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/><path d="m9 10-5 5 5 5" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/></svg>`;
const LEFT = `<svg viewBox="0 0 24 24" aria-hidden="true"><path d="m12 19-7-7 7-7M19 12H5" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/></svg>`;
export const CHIP = {
  enter: `<span class="kchip" aria-hidden="true">${RETURN}</span>`,
  escape: `<span class="kchip" aria-hidden="true">esc</span>`,
  left: `<span class="kchip" aria-hidden="true">${LEFT}</span>`,
};

/** Two labels in one place: the button keeps the wider one's width. */
export const swap = (a, b) => `<span class="swap"><span class="a">${a}</span><span class="b" aria-hidden="true">${b}</span></span>`;

/** Band 1: who is asking, and from where. */
export function strip(c, total = 1) {
  return `<div class="p-strip">
    <div class="p-who">
      <span class="app-icon ${c.icon}" aria-hidden="true">${c.icon === "term" ? "&gt;_" : ""}</span>
      <b>${esc(c.project)}</b>
      ${c.branch ? `<span class="branch">${BRANCH}${esc(c.branch)}</span>` : ""}
      <span class="count" ${total > 1 ? "" : "hidden"} aria-label="First of ${total} waiting">1/<span class="count-n">${total}</span></span>
    </div>
    <div class="p-where">${esc(c.session)} · ${esc(c.app)} · just now</div>
  </div>`;
}

/** "Always allow …": `c.alwaysHtml` as written, or a code rule in this project. */
const alwaysRow = (c) => c.alwaysHtml || c.always
  ? `<label class="always"><input type="checkbox" class="armable" data-always><span>Always allow ${c.alwaysHtml || `<code>${esc(c.always)}</code> in this project`}</span></label>`
  : "";

/** A plan's line: a heading, a list item, or text, `code` apart. */
function planLine(line) {
  const inline = (s) => esc(s).replace(/`([^`]+)`/g, "<code>$1</code>");
  if (line.startsWith("## ")) return `<div class="h">${inline(line.slice(3))}</div>`;
  const item = line.match(/^(\d+\.|-) (.*)$/);
  if (item) return `<div class="li"><span class="m">${item[1] === "-" ? "•" : item[1]}</span><span>${inline(item[2])}</span></div>`;
  return `<div class="p">${inline(line)}</div>`;
}

/** Band 2 of a permission request: Claude's words first, then the exact thing. */
export function permissionBody(c) {
  if (c.kind === "command") {
    return `<div class="p-body">
      <div><div class="p-kind">${esc(c.label)}</div><div class="p-title">${esc(c.title)}</div></div>
      <div class="term"><span class="prompt">$ </span>${esc(c.command)}</div>
      ${c.always ? `<label class="always"><input type="checkbox" class="armable" data-always><span>Always allow <code>${esc(c.always)}</code> in this project</span></label>` : ""}
    </div>`;
  }
  if (c.kind === "edit") {
    return `<div class="p-body">
      <div class="p-titlerow"><div><div class="p-kind">Edit</div><div class="p-title">${esc(c.file)}</div></div>
        <span class="stat"><span class="plus">+${c.new.length}</span> <span class="minus">−${c.old.length}</span></span></div>
      ${diff(c)}
    </div>`;
  }
  if (c.kind === "plan") {
    return `<div class="p-body">
      <div><div class="p-kind">Plan</div><div class="p-title">${esc(c.title)}</div></div>
      <div class="term plan-text">${c.plan.map(planLine).join("")}</div>
    </div>`;
  }
  if (c.kind === "search") {
    return `<div class="p-body">
      <div><div class="p-kind">Web search</div><div class="p-title">${esc(c.query)}</div></div>
      ${alwaysRow(c)}
    </div>`;
  }
  if (c.kind === "read") {
    return `<div class="p-body">
      <div><div class="p-kind">Read</div><div class="p-title">${esc(c.file)}</div></div>
      <div class="term">${esc(c.path)}</div>
      ${alwaysRow(c)}
    </div>`;
  }
  if (c.kind === "notebook") {
    const lang = language(c.path);
    const rows = c.source.map((l, i) => `<div class="row"><span class="s" aria-hidden="true">${i + 1}</span><span class="ln">${lang ? painted(l, 0, roles(l, lang)) : esc(l)}</span></div>`).join("");
    return `<div class="p-body">
      <div class="p-titlerow"><div><div class="p-kind">Notebook</div><div class="p-title">${esc(c.file)}</div></div>
        <span class="stat cell">${esc(c.cell)}</span></div>
      <div class="term diff nb"><div class="path">${esc(c.path)}</div>${rows}</div>
    </div>`;
  }
  if (c.kind === "fetch") {
    return `<div class="p-body">
      <div><div class="p-kind">Web fetch</div><div class="p-title">${esc(c.title)}</div></div>
      <div class="term url">${esc(c.url)}</div>
      ${c.always ? `<label class="always"><input type="checkbox" class="armable" data-always><span>Always allow <code>${esc(c.always)}</code></span></label>` : ""}
    </div>`;
  }
  if (c.kind === "mcp") {
    const rows = Object.entries(c.input).map(([k, v]) => `<div class="kv"><span class="k">${esc(k)}</span><span class="v">${esc(typeof v === "string" ? v : JSON.stringify(v))}</span></div>`).join("");
    return `<div class="p-body">
      <div><div class="p-kind">MCP tool · ${esc(c.server)}</div><div class="p-title">${esc(c.title)}</div></div>
      <div class="term mcp"><div class="tool">${esc(c.tool)}</div>${rows}</div>
    </div>`;
  }
  throw new Error(`no body for ${c.kind}`);
}

/** Band 3 of a permission request: "Answer in …", Deny, Allow. A plan's are
 * Claude's own words: Keep planning, Approve. */
export function permissionFooter(c) {
  const plan = c.kind === "plan";
  const allow = plan ? "Approve" : c.always || c.alwaysHtml ? swap("Allow", "Always allow") : "Allow";
  return `<div class="p-actions">
    <button class="p-btn quiet armable" type="button" data-act="claude" title="Escape">Answer in ${esc(c.app)} ${ARROW}${CHIP.escape}</button>
    <span class="p-pair">
      <button class="p-btn armable" type="button" data-act="deny">${plan ? "Keep planning" : "Deny"}</button>
      <button class="p-btn primary armable" type="button" data-act="allow" title="Return">${allow}${CHIP.enter}</button>
    </span>
  </div>`;
}

// ---------- code colors, by file type (as YaapCore's Syntax): keywords,
// strings, numbers and comments, under the diff's marks. Color only.

const words = (s) => new Set(s.split(" "));
const LANGS = {
  js: { kw: words("const let var function return if else for while do switch case default break continue class extends new this super import export from as async await yield try catch finally throw typeof instanceof in of delete void static interface type enum implements private public protected readonly"),
    lit: words("true false null undefined"), line: ["//"], block: ["/*", "*/"], quotes: "\"'`" },
  py: { kw: words("def class return if elif else for while in not and or is import from as with try except finally raise pass break continue lambda yield async await self"),
    lit: words("True False None"), line: ["#"], quotes: "\"'" },
  swift: { kw: words("let var func if else guard return for in while switch case default break continue struct class enum protocol extension import init self static private public throws throw try catch do async await"),
    lit: words("true false nil"), line: ["//"], block: ["/*", "*/"], quotes: "\"" },
};
const EXT = { js: "js", mjs: "js", jsx: "js", ts: "js", tsx: "js", py: "py", ipynb: "py", swift: "swift" };

export const language = (path) => EXT[(path.split(".").pop() || "").toLowerCase()];

/** Each character's role: "k", "s", "n", "c", or null. */
export function roles(line, lang) {
  const L = LANGS[lang];
  const out = new Array(line.length).fill(null);
  const set = (from, to, role) => { for (let i = from; i < to; i++) out[i] = role; };
  let i = 0;
  while (i < line.length) {
    const c = line[i];
    if (L.block && line.startsWith(L.block[0], i)) {
      const end = line.indexOf(L.block[1], i + L.block[0].length);
      const to = end < 0 ? line.length : end + L.block[1].length;
      set(i, to, "c"); i = to; continue;
    }
    if (L.line.some((m) => line.startsWith(m, i))) { set(i, line.length, "c"); break; }
    if (L.quotes.includes(c)) {
      let j = i + 1;
      while (j < line.length && line[j] !== c) j += line[j] === "\\" ? 2 : 1;
      const to = Math.min(j + 1, line.length);
      set(i, to, "s"); i = to; continue;
    }
    if (/[0-9]/.test(c) && (i === 0 || !/[\w$]/.test(line[i - 1]))) {
      let j = i + 1;
      while (j < line.length && /[\w.]/.test(line[j])) j++;
      set(i, j, "n"); i = j; continue;
    }
    if (/[A-Za-z_$]/.test(c)) {
      let j = i + 1;
      while (j < line.length && /[\w$]/.test(line[j])) j++;
      const w = line.slice(i, j);
      if (L.lit.has(w)) set(i, j, "n");
      else if (L.kw.has(w)) set(i, j, "k");
      i = j; continue;
    }
    i++;
  }
  return out;
}

/** `text` (starting at `at` in its line), its runs in their roles' colors. */
function painted(text, at, r) {
  if (!r) return esc(text);
  let html = "", run = "", role = null;
  const flush = () => { if (run) html += role ? `<span class="t-${role}">${esc(run)}</span>` : esc(run); run = ""; };
  for (let i = 0; i < text.length; i++) {
    const next = r[at + i] || null;
    if (next !== role) { flush(); role = next; }
    run += text[i];
  }
  flush();
  return html;
}

/** A whole permission card. */
export const permissionCard = (c, total = 1) => strip(c, total) + permissionBody(c) + permissionFooter(c);

// ---------- edits: the changed words stand out (as YaapCore's WordDiff)

const tokens = (s) => s.match(/\s+|\w+|[^\w\s]/g) || [];
const isSpace = (t) => /^\s+$/.test(t);

// Which tokens of a and b are common to both (longest common subsequence).
function common(a, b) {
  const n = a.length, m = b.length;
  const dp = Array.from({ length: n + 1 }, () => new Uint16Array(m + 1));
  for (let i = n - 1; i >= 0; i--)
    for (let j = m - 1; j >= 0; j--)
      dp[i][j] = a[i] === b[j] ? dp[i + 1][j + 1] + 1 : Math.max(dp[i + 1][j], dp[i][j + 1]);
  const ka = new Array(n).fill(false), kb = new Array(m).fill(false);
  for (let i = 0, j = 0; i < n && j < m;) {
    if (a[i] === b[j]) { ka[i] = kb[j] = true; i++; j++; }
    else if (dp[i + 1][j] >= dp[i][j + 1]) i++;
    else j++;
  }
  return { ka, kb, length: dp[0][0] };
}

function similarity(a, b) {
  const ta = tokens(a).filter((t) => !isSpace(t)), tb = tokens(b).filter((t) => !isSpace(t));
  return (2 * common(ta, tb).length) / (ta.length + tb.length || 1);
}

// Pairs each old line with the most similar new line after the last pair.
function pairLines(old, neu) {
  const pairs = new Map();
  let from = 0;
  old.forEach((line, i) => {
    let best = -1, score = 0.4;
    for (let j = from; j < neu.length; j++) {
      const s = similarity(line, neu[j]);
      if (s > score) { score = s; best = j; }
    }
    if (best >= 0) { pairs.set(i, best); from = best + 1; }
  });
  return pairs;
}

// A line with the words it doesn't share with `other` marked, in its code
// colors when `lang` is known.
function marked(line, other, lang) {
  const r = lang ? roles(line, lang) : null;
  if (other === undefined) return painted(line, 0, r);
  const a = tokens(line);
  const { ka } = common(a, tokens(other));
  let html = "", run = "", runAt = 0, pos = 0;
  const flush = () => {
    const trail = run.match(/\s*$/)[0];
    const body = run.slice(0, run.length - trail.length);
    if (run.trim()) html += `<mark>${painted(body, runAt, r)}</mark>${painted(trail, runAt + body.length, r)}`;
    else html += painted(run, runAt, r);
    run = "";
  };
  a.forEach((t, k) => {
    if (ka[k] || (isSpace(t) && !run)) { flush(); html += painted(t, pos, r); }
    else { if (!run) runAt = pos; run += t; }
    pos += t.length;
  });
  flush();
  return html;
}

export function diff(c) {
  const pairs = pairLines(c.old, c.new);
  const back = new Map([...pairs].map(([i, j]) => [j, i]));
  const lang = language(c.path);
  const row = (cls, sign, html) => `<div class="row ${cls}"><span class="s" aria-hidden="true">${sign}</span><span class="ln">${html}</span></div>`;
  const removed = c.old.map((l, i) => row("rm", "−", marked(l, pairs.has(i) ? c.new[pairs.get(i)] : undefined, lang))).join("");
  const added = c.new.map((l, j) => row("add", "+", marked(l, back.has(j) ? c.old[back.get(j)] : undefined, lang))).join("");
  return `<div class="term diff"><div class="path">${esc(c.path)}</div>${removed}${added}</div>`;
}
