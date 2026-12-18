// What every page of Yaap's site does: the links, the icons, the phone
// menu, the copy buttons, the questions and the reveals. Nothing here talks
// to a server. Motion follows design/README.md: one curve, short, eased out,
// fades only with Reduce Motion.

import { mount } from "../vendor/morph/dom.js";
import { svg as drawing } from "../vendor/morph/index.js";
import * as markup from "./icons.js";

/** Every icon, read once from Phosphor's SVG into a drawing morph can move. */
export const icons = Object.fromEntries(Object.entries(markup).map(([name, svg]) => [name, drawing(svg)]));

export const $ = (s, root = document) => root.querySelector(s);
export const $$ = (s, root = document) => [...root.querySelectorAll(s)];
export const EASE_OUT = "cubic-bezier(.23, 1, .32, 1)";
const motionQuery = matchMedia("(prefers-reduced-motion: reduce)");
export const reduced = () => motionQuery.matches;
export const animate = (el, frames, options) => el.animate(frames, { easing: EASE_OUT, ...options });

// ---------------------------------------------------------------- links
// The site goes live with the public repository (PLAN.md, Going public), so
// these lead somewhere from its first day. An empty one leaves the link on a
// page of this site (see site/README.md).
// true since the public repository and its 0.9.0 release (Dec 14). Set it
// back to false only if they ever go away: the links stay on this site and
// each Download says it's coming, rather than leading to GitHub's 404.
const PUBLIC = true;
const LINKS = {
  download: "https://github.com/cesarvenzac/yaap/releases/latest/download/Yaap.dmg",
  github: "https://github.com/cesarvenzac/yaap",
  tip: "", // the tip page, once it's chosen
  security: "https://github.com/cesarvenzac/yaap/security/advisories/new",
};
for (const [key, url] of Object.entries(LINKS)) {
  if (!url || !PUBLIC) continue;
  for (const a of $$(`[data-${key}]`)) a.href = url;
}
if (PUBLIC) {
  // A press on Download is the step Deisk counts as the site's goal (privacy.html, This website).
  for (const a of $$("[data-download]")) {
    a.dataset.deisk = "get-yaap";
    a.dataset.deiskLabel = "mac";
  }
} else {
  // Not yet: a quiet label in place of each Download, not a link, and no goal.
  for (const a of $$("[data-download]")) {
    const soon = document.createElement("span");
    const small = a.classList.contains("btn-small"); // the header's, where 320 px is tight
    soon.className = `btn btn-quiet is-soon${small ? " btn-small" : ""}`;
    soon.textContent = small ? "Soon" : "Coming 14 December";
    if (small) soon.setAttribute("aria-label", "Coming 14 December");
    a.replaceWith(soon);
  }
}

// ---------------------------------------------------------------- the ツ
// Every ツ on the page, drawn as its three shapes (its eyes and its smile)
// rather than one, so it can wink.
const tsu = $("#tsu");
if (tsu) {
  const [rightEye, smile, leftEye] = $("path", tsu).getAttribute("d").match(/M[^M]+/g);
  for (const svg of $$("svg.tsu")) {
    svg.setAttribute("viewBox", tsu.getAttribute("viewBox"));
    svg.innerHTML = faceParts();
  }
  icons.Tsu = drawing(`<svg viewBox="${tsu.getAttribute("viewBox")}"><path d="${$("path", tsu).getAttribute("d")}"/></svg>`);
}

/** The ツ's three parts, for an <svg class="tsu">. */
function faceParts() {
  const [rightEye, smile, leftEye] = $("path", $("#tsu")).getAttribute("d").match(/M[^M]+/g);
  return [[leftEye, "eye"], [rightEye, "eye"], [smile, "smile"]]
    .map(([d, part]) => `<path class="${part}" fill="currentColor" d="${d}"/>`).join("");
}

/** A new face: an <svg class="tsu"> drawn from the ツ's parts. */
function newFace() {
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  svg.setAttribute("class", "tsu");
  svg.setAttribute("viewBox", $("#tsu").getAttribute("viewBox"));
  svg.setAttribute("aria-hidden", "true");
  svg.innerHTML = faceParts();
  return svg;
}

/**
 * The ツ's face (styles.css, "the ツ's face"):
 * "wink", "blink", "happy" (squint and smile) and "alert" play once;
 * "sleep" holds until it's turned off with face(svg, "sleep", false).
 */
const FACES = { wink: 300, blink: 280, happy: 720, alert: 340 };
export function face(svg, expression, on = true) {
  if (!svg) return;
  if (expression === "sleep") return void svg.classList.toggle("face-sleep", on);
  if (reduced()) return;
  const name = `face-${expression}`;
  svg.classList.remove(name);
  void svg.getBoundingClientRect(); // start again if it was mid-way
  svg.classList.add(name);
  clearTimeout(svg[name]);
  svg[name] = setTimeout(() => svg.classList.remove(name), FACES[expression] + 40);
}
export const wink = (svg) => face(svg, "wink");

// The header's ツ winks once as you arrive, once a visit.
{
  let seen = false;
  try {
    seen = sessionStorage.getItem("yaap-winked") === "1";
    sessionStorage.setItem("yaap-winked", "1");
  } catch {}
  if (!seen) setTimeout(() => wink($("header a.brand svg.tsu")), 1400);
}

// ---------------------------------------------------------------- icons
// <svg data-icon="Copy"> draws a Phosphor icon; icon(svg, name) returns it,
// ready to morph to another with .to(icons.Check).
// Icons change on a stiff, critically damped spring: about a quarter of a
// second, no bounce. (morph's own default is softer, for illustrations.)
const SNAP = { stiffness: 560, damping: 46 };
export function icon(svg, name, options = {}) {
  const source = icons[name];
  if (!source) throw new Error(`no icon ${name}`);
  svg.setAttribute("aria-hidden", "true");
  return mount(svg, source, { strokeWidth: Number(svg.dataset.stroke) || 2, spring: SNAP, ...options });
}

/** Draws every <svg data-icon> in `root` that isn't drawn yet. */
export function drawIcons(root = document) {
  for (const svg of $$("svg[data-icon]", root)) {
    if (svg.dataset.drawn) continue;
    svg.dataset.drawn = "1";
    svg.icon = icon(svg, svg.dataset.icon);
  }
}
drawIcons();

/** The replay control: one for every "again" on the site. */
export const replayButton = (label, attrs = "") =>
  `<button class="replay-button" type="button" ${attrs}><svg class="i" data-icon="RotateCcw"></svg><span>${label}</span></button>`;
// Its arrow turns back once as you press it.
document.addEventListener("click", (event) => {
  const button = event.target.closest(".replay-button");
  if (!button || reduced()) return;
  animate($("svg", button), [{ transform: "rotate(0)" }, { transform: "rotate(-360deg)" }], { duration: 450 });
});

// <svg data-morph="EyeOff Eye">: shows the first, and morphs to the second
// once, a beat after it scrolls into view: what each claim is about.
const morphing = new IntersectionObserver((entries) => {
  for (const entry of entries) {
    if (!entry.isIntersecting) continue;
    morphing.unobserve(entry.target);
    const [, to] = entry.target.dataset.morph.split(" ");
    setTimeout(() => entry.target.icon.to(icons[to]), 120);
  }
}, { threshold: 0.6 });
for (const svg of $$("svg[data-morph]")) {
  const [from] = svg.dataset.morph.split(" ");
  svg.icon = icon(svg, from, { strokeWidth: 1.75 });
  morphing.observe(svg);
}

// ---------------------------------------------------------------- light, dark
// The system's look until you choose; then yours, remembered on this
// device. The sun morphs into the moon. The page changes in one crossfade
// where the browser can (160 ms), at once otherwise.
const themeButton = $(".theme-button");
if (themeButton) {
  const root = document.documentElement;
  const system = matchMedia("(prefers-color-scheme: dark)");
  const isDark = () => (root.dataset.theme ? root.dataset.theme === "dark" : system.matches);
  const glyph = icon($("svg", themeButton), isDark() ? "Moon" : "Sun");
  const show = (dark = isDark()) => {
    glyph.to(icons[dark ? "Moon" : "Sun"]);
    themeButton.setAttribute("aria-pressed", String(dark));
  };
  show();
  system.addEventListener("change", () => root.dataset.theme || show());
  themeButton.addEventListener("click", () => {
    const next = isDark() ? "light" : "dark";
    const apply = () => {
      root.dataset.theme = next;
      try { localStorage.setItem("yaap-theme", next); } catch {}
    };
    if (document.startViewTransition && !reduced()) {
      const fade = document.startViewTransition(apply);
      // A second click mid-fade skips the first fade; the theme still changes.
      fade.ready.catch(() => {});
      fade.finished.catch(() => {});
    } else apply();
    show(next === "dark"); // the crossfade applies it a moment later
  });
}

// ---------------------------------------------------------------- the menu
// On a phone the links fold into a menu: ☰ morphs to ×, and the sheet drops
// 4 px from under the bar.
const menuButton = $(".menu-button");
const sheet = $("#menu");
if (menuButton && sheet) {
  const glyph = icon($("svg", menuButton), "Menu");
  const setOpen = (open) => {
    if (open === !sheet.hidden) return;
    menuButton.setAttribute("aria-expanded", String(open));
    menuButton.setAttribute("aria-label", open ? "Close menu" : "Menu");
    glyph.to(open ? icons.X : icons.Menu);
    if (open) {
      sheet.hidden = false;
      if (!reduced()) animate(sheet, [{ opacity: 0, transform: "translateY(-4px)" }, { opacity: 1, transform: "none" }], { duration: 180 });
    } else {
      animate(sheet, [{ opacity: 1 }, { opacity: 0 }], { duration: 120 }).finished.then(() => {
        if (menuButton.getAttribute("aria-expanded") === "false") sheet.hidden = true;
      });
    }
  };
  menuButton.addEventListener("click", () => setOpen(sheet.hidden));
  addEventListener("keydown", (event) => event.key === "Escape" && !sheet.hidden && (setOpen(false), menuButton.focus()));
  sheet.addEventListener("click", (event) => event.target.closest("a") && setOpen(false));
  matchMedia("(min-width: 821px)").addEventListener("change", (event) => event.matches && setOpen(false));
}

// ---------------------------------------------------------------- copy buttons
// The copy icon morphs into a check and "Copy" crossfades into "Copied",
// in a button that keeps its width.
for (const button of $$("[data-copy]")) {
  const svg = $("svg", button);
  const glyph = svg ? icon(svg, "Copy") : null;
  const label = $(".swap", button);
  let back = null;
  button.addEventListener("click", async () => {
    let copied = true;
    try {
      await navigator.clipboard.writeText(button.dataset.copy);
    } catch {
      copied = false;
    }
    if (!copied) {
      // No clipboard here: select the command, ready to copy by hand.
      const code = button.parentElement.querySelector("code");
      if (code) getSelection().selectAllChildren(code);
    }
    $(".b", button).textContent = copied ? "Copied" : isMac ? "Press ⌘C" : "Press Ctrl+C";
    label.parentElement.classList.add("alt");
    if (copied) glyph?.to(icons.Check);
    clearTimeout(back);
    back = setTimeout(() => {
      label.parentElement.classList.remove("alt");
      glyph?.to(icons.Copy);
    }, 1600);
  });
}

// ---------------------------------------------------------------- questions
// The answer opens in 220 ms and closes in 160 ms (leaving is quicker), the
// text rising 4 px as it fades in, and + morphs to −. Clicked mid-way, it
// turns back from where it is. Reduce Motion: no height change, a fade.
for (const details of $$("details.faq")) {
  const summary = $("summary", details);
  const body = $(".faq-a", details);
  const glyph = icon($("svg", summary), details.open ? "Minus" : "Plus");
  let running = null;
  summary.addEventListener("click", (event) => {
    event.preventDefault();
    const opening = !details.open || details.dataset.closing === "true";
    const from = body.getBoundingClientRect().height;
    running?.cancel();
    details.dataset.closing = String(!opening);
    if (opening) details.open = true;
    glyph.to(opening ? icons.Minus : icons.Plus);
    summary.setAttribute("aria-expanded", String(opening));
    const done = () => {
      running = null;
      body.style.height = "";
      if (!opening) details.open = false;
      details.dataset.closing = "false";
    };
    if (reduced()) {
      if (opening) animate(body, [{ opacity: 0 }, { opacity: 1 }], { duration: 150 });
      return done();
    }
    const to = opening ? body.scrollHeight : 0;
    running = animate(body, [{ height: `${from}px` }, { height: `${to}px` }], { duration: opening ? 220 : 160 });
    if (opening) animate(body.firstElementChild, [{ opacity: 0, transform: "translateY(-4px)" }, { opacity: 1, transform: "none" }], { duration: 160, delay: 40, fill: "backwards" });
    else animate(body.firstElementChild, [{ opacity: 1 }, { opacity: 0 }], { duration: 120 });
    running.finished.then(done, () => {});
  });
}

// ---------------------------------------------------------------- reveals
// Sections rise 12 px and fade in once as they come into view, 500 ms, with
// siblings 50 ms apart. They never wait for a click: they're decoration.
const revealing = new IntersectionObserver((entries) => {
  for (const entry of entries) {
    if (!entry.isIntersecting) continue;
    revealing.unobserve(entry.target);
    entry.target.classList.add("in");
  }
}, { rootMargin: "0px 0px -8% 0px" });
for (const group of $$("[data-reveal-group]")) {
  [...group.children].forEach((child, i) => {
    child.dataset.reveal = "";
    child.style.setProperty("--i", String(i));
  });
}
for (const el of $$("[data-reveal]")) revealing.observe(el);

// ---------------------------------------------------------------- platform
// "⌘" on a Mac, "Ctrl" elsewhere, wherever the page names the key.
export const isMac = /Mac|iPhone|iPad/.test(navigator.platform || navigator.userAgent);
for (const el of $$("[data-mod]")) el.textContent = isMac ? "⌘" : "Ctrl";
// The shortcut that gives the panel the keys (design/README.md, Keys).
for (const el of $$("[data-focus-key]")) el.textContent = isMac ? "⌃⌥Y" : "Ctrl+Alt+Y";

// Yaap's identity, the parts that move: the ribbon, the mosaic, the dither.
import("./identity.js");
