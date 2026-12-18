// Yaap's atom and mark, for the set: the ツ's eye and its face, from the mark's own outline
// (Source Han Sans Heavy's ツ, corners softened at R 48; the drawn name from its Bold cut at
// R 30: brand/README.md). The open eye is the mark's own path; the other states come from its
// geometry, never from squashing it:
//   open   the eye as the mark draws it: a request waits
//   shut   a round-ended line across the eye's width, at its own slant: nothing to do
//   wide   the eye scaled evenly about its centre: a request has just arrived
//
// In set.html, mark elements and call draw():
//   <svg data-eye="open|shut|wide"></svg>   one eye (the left one)
//   <svg data-pair></svg>                    the ツ's two eyes, without the smile
//   <svg data-face="awake|doze|alert|wink|smile"></svg>   the ツ
//   <svg data-name></svg>                    the drawn "yaap"
//   <div data-row="12" data-states="oo-ow-"></div>   a row of eyes in the four blues (o open,
//                                                    - shut, w wide); the states repeat
//   <div data-eyes="8x4" data-open="3,10" data-wide="21"></div>   a grid, shut but for those

export const TSU_VIEWBOX = "67 -779 863 827";
export const EYE_VIEWBOX = "60 -726 260 345"; // the left eye, with a little room
export const PAIR_VIEWBOX = "60 -788 528 406"; // both eyes, as the mark places them
export const NAME_VIEWBOX = "14 -575 2292 805";
export const LEFT_EYE = "M169.68 -708.29L100.37 -684.47C79.68 -677.36 73.36 -661.18 82.57 -641.33C110.08 -582.01 150.11 -482.52 172.04 -419.95C178.51 -401.48 193.27 -394.11 211.66 -400.81L283.46 -426.97C300.53 -433.19 307.47 -447.57 301.15 -464.61C276.94 -529.87 234.30 -631.10 206.27 -692.71C199.40 -707.82 185.38 -713.69 169.68 -708.29Z";
export const RIGHT_EYE = "M448.60 -771.00L380.60 -748.69C360.39 -742.06 353.73 -726.28 362.23 -706.79C388.14 -647.32 422.54 -556.82 442.48 -496.98C448.64 -478.48 463.29 -470.94 481.70 -477.37L551.10 -501.61C567.780 -507.43 575.00 -521.41 569.40 -538.16C548.30 -601.16 508.76 -701.30 484.03 -755.81C477.46 -770.31 463.73 -775.96 448.60 -771.00Z";
export const SMILE = "M896.97 -708.47L814.16 -732.21C792.98 -738.28 778.67 -728.55 775.35 -706.77C753.49 -563.26 695.29 -409.77 626.00 -322.00C535.89 -208.03 403.63 -124.51 279.56 -79.69C249.79 -68.94 244.71 -50.29 267.09 -27.91L329.31 34.31C337.80 42.80 349.91 45.45 361.03 40.94C498.12 -14.55 635.41 -112.80 736.00 -245.00C819.00 -354.00 876.00 -513.00 904.00 -622.00C907.56 -635.07 912.19 -650.96 917.66 -666.94C924.55 -687.10 917.45 -702.60 896.97 -708.470Z";
export const NAME = `<g fill="currentColor"><path d="M128.00 224.00C253.00 224.00 313.00 149.00 362.00 17.00L547.28 -520.22C555.79 -544.88 545.01 -560.00 518.92 -560.00L442.40 -560.00C428.51 -560.00 417.58 -551.84 413.64 -538.52L343.00 -300.00C329.20 -248.73 315.39 -195.52 303.51 -144.19C303.19 -142.83 302.14 -142.00 300.75 -142.00L300.25 -142.00C298.86 -142.00 297.76 -142.82 297.36 -144.16C281.63 -197.44 267.77 -250.67 251.00 -300.00L168.94 -539.72C164.64 -552.29 153.85 -560.00 140.56 -560.00L58.19 -560.00C30.79 -560.00 20.20 -544.39 30.31 -518.93L230.73 -14.20C231.52 -12.22 231.63 -9.74 231.03 -7.69L222.00 23.00C206.00 72.00 174.00 108.00 117.00 108.00C110.17 108.00 102.51 106.90 95.33 105.41C84.47 103.17 76.42 107.61 73.84 118.40L57.75 185.73C53.57 203.26 61.58 217.36 79.35 220.32C93.29 222.64 108.78 224.00 128.00 224.00Z" transform="translate(0.0 0)"/><path d="M216.00 14.00C280.24 14.00 335.69 -16.28 383.32 -58.50C384.36 -59.43 385.86 -60.00 387.25 -60.00L387.75 -60.00C389.14 -60.00 390.14 -59.16 390.37 -57.78L395.82 -25.07C398.41 -9.53 409.66 0.00 425.41 0.00L490.00 0.00C508.60 0.00 520.00 -11.40 520.00 -30.00L520.00 -327.00C520.00 -489.00 447.00 -574.00 305.00 -574.00C227.66 -574.00 156.51 -547.74 96.28 -514.23C81.03 -505.74 77.01 -490.55 85.19 -475.14L109.22 -429.85C118.38 -412.58 134.19 -408.33 151.40 -417.60C193.73 -440.41 235.19 -456.00 278.00 -456.00C343.05 -456.00 368.11 -418.67 372.44 -368.31C372.93 -362.55 369.48 -358.63 363.73 -357.98C145.33 -333.25 51.00 -270.35 51.00 -153.00C51.00 -57.00 116.00 14.00 216.00 14.00ZM265.00 -101.00C222.00 -101.00 191.00 -120.00 191.00 -164.00C191.00 -213.59 233.55 -249.94 361.85 -266.63C368.76 -267.52 373.00 -263.73 373.00 -256.76L373.00 -160.14C373.00 -157.57 371.89 -154.88 370.06 -153.08C336.25 -119.89 305.82 -101.00 265.00 -101.00Z" transform="translate(556.0 0)"/><path d="M216.00 14.00C280.24 14.00 335.69 -16.28 383.32 -58.50C384.36 -59.43 385.86 -60.00 387.25 -60.00L387.75 -60.00C389.14 -60.00 390.14 -59.16 390.37 -57.78L395.82 -25.07C398.41 -9.53 409.66 0.00 425.41 0.00L490.00 0.00C508.60 0.00 520.00 -11.40 520.00 -30.00L520.00 -327.00C520.00 -489.00 447.00 -574.00 305.00 -574.00C227.66 -574.00 156.51 -547.74 96.28 -514.23C81.03 -505.74 77.01 -490.55 85.19 -475.14L109.22 -429.85C118.38 -412.58 134.19 -408.33 151.40 -417.60C193.73 -440.41 235.19 -456.00 278.00 -456.00C343.05 -456.00 368.11 -418.67 372.44 -368.31C372.93 -362.55 369.48 -358.63 363.73 -357.98C145.33 -333.25 51.00 -270.35 51.00 -153.00C51.00 -57.00 116.00 14.00 216.00 14.00ZM265.00 -101.00C222.00 -101.00 191.00 -120.00 191.00 -164.00C191.00 -213.59 233.55 -249.94 361.85 -266.63C368.76 -267.52 373.00 -263.73 373.00 -256.76L373.00 -160.14C373.00 -157.57 371.89 -154.88 370.06 -153.08C336.25 -119.89 305.82 -101.00 265.00 -101.00Z" transform="translate(1129.0 0)"/><path d="M109.00 215.00L196.00 215.00C214.60 215.00 226.00 203.60 226.00 185.00L226.00 44.00L222.36 -22.27C221.52 -37.60 227.73 -40.37 239.85 -30.95C277.10 -2.02 318.19 14.00 360.00 14.00C483.00 14.00 598.00 -97.00 598.00 -289.00C598.00 -461.00 515.00 -574.00 378.00 -574.00C317.44 -574.00 260.83 -542.46 214.03 -502.87C213.39 -502.33 212.49 -502.00 211.65 -502.00L211.35 -502.00C210.51 -502.00 209.90 -502.50 209.75 -503.33L203.63 -535.59C200.76 -550.72 189.56 -560.00 174.15 -560.00L109.00 -560.00C90.40 -560.00 79.00 -548.60 79.00 -530.00L79.00 185.00C79.00 203.60 90.40 215.00 109.00 215.00ZM328.00 -107.00C298.01 -107.00 264.27 -117.30 229.50 -146.04C227.31 -147.85 226.00 -150.74 226.00 -153.59L226.00 -391.86C226.00 -394.43 227.11 -397.12 228.94 -398.91C265.76 -434.97 298.98 -453.00 336.00 -453.00C413.00 -453.00 447.00 -394.00 447.00 -287.00C447.00 -165.00 394.00 -107.00 328.00 -107.00Z" transform="translate(1702.0 0)"/></g>`;

/** Each eye's centre, the direction across it (its width), and its width, in glyph units. Its
 *  length runs at 21.8° from upright; across it is square to that. Measured from the outline. */
export const EYE = {
  left: { cx: 191.0, cy: -555.0, ux: 0.929, uy: -0.371, w: 136 },
  right: { cx: 465.8, cy: -624.8, ux: 0.936, uy: -0.351, w: 134 },
};
const SHUT_THICKNESS = 0.37; // a shut eye's line, as a share of the eye's width
const WIDE = 1.14;

/** The eye's blues, in the ribbon's order. Used only together, in rows of eyes. */
export const BLUES = ["#C9D9FB", "#8FB0FF", "#3573FF", "#1F4FD6"];

/** For motion only: an eye closing along its slant (as the site's menu bar dozes). A still uses
 *  the drawn states above. */
export const SQUASH = (k) => `rotate(-21deg) scaleY(${k}) rotate(21deg)`;

/** One eye in a state, as SVG markup. */
export function eyeMarkup(which = "left", state = "open", cls = "") {
  const e = EYE[which];
  if (state === "shut") {
    const t = e.w * SHUT_THICKNESS, h = e.w / 2 - t / 2;
    const f = (n) => n.toFixed(1);
    return `<line class="eye ${which} shut ${cls}" x1="${f(e.cx - h * e.ux)}" y1="${f(e.cy - h * e.uy)}" x2="${f(e.cx + h * e.ux)}" y2="${f(e.cy + h * e.uy)}" stroke="currentColor" stroke-width="${f(t)}" stroke-linecap="round"/>`;
  }
  const d = which === "left" ? LEFT_EYE : RIGHT_EYE;
  const wide = state === "wide" ? ` style="transform: scale(${WIDE})"` : "";
  return `<path class="eye ${which} ${cls}" fill="currentColor" d="${d}"${wide}/>`;
}

const SMILE_UP = "rotate(-8deg) scale(1.07)";
const FACES = {
  awake: ["open", "open", false],
  doze: ["shut", "shut", false],
  alert: ["wide", "wide", false],
  wink: ["open", "shut", true],
  smile: ["open", "open", true],
};

/** The ツ in a state, as SVG markup (without the <svg>). */
export function faceMarkup(state = "awake") {
  const [l, r, up] = FACES[state] ?? FACES.awake;
  return eyeMarkup("left", l) + eyeMarkup("right", r) +
    `<path class="smile" fill="currentColor" d="${SMILE}"${up ? ` style="transform: ${SMILE_UP}"` : ""}/>`;
}

const STATE = { o: "open", "-": "shut", w: "wide" };

/** Fill every marked element under root. */
export function draw(root = document) {
  for (const el of root.querySelectorAll("svg[data-eye]")) {
    el.setAttribute("viewBox", EYE_VIEWBOX);
    el.innerHTML = eyeMarkup("left", el.dataset.eye || "open");
  }
  for (const el of root.querySelectorAll("svg[data-pair]")) {
    el.setAttribute("viewBox", PAIR_VIEWBOX);
    const s = el.dataset.pair || "open";
    el.innerHTML = eyeMarkup("left", s) + eyeMarkup("right", s);
  }
  for (const el of root.querySelectorAll("svg[data-face]")) {
    el.setAttribute("viewBox", TSU_VIEWBOX);
    el.innerHTML = faceMarkup(el.dataset.face || "awake");
  }
  for (const el of root.querySelectorAll("svg[data-name]")) {
    el.setAttribute("viewBox", NAME_VIEWBOX);
    el.innerHTML = NAME;
  }
  for (const el of root.querySelectorAll("[data-row]")) {
    const count = Number(el.dataset.row);
    const states = el.dataset.states || "o";
    el.innerHTML = Array.from({ length: count }, (_, i) => {
      const state = STATE[states[i % states.length]] || "open";
      const color = el.dataset.color || BLUES[i % 4];
      return `<svg viewBox="${EYE_VIEWBOX}" class="${state}" style="color: ${color}">${eyeMarkup("left", state)}</svg>`;
    }).join("");
  }
  for (const el of root.querySelectorAll("[data-eyes]")) {
    const [cols, rows] = el.dataset.eyes.split("x").map(Number);
    const list = (name) => new Set((el.dataset[name] || "").split(",").filter(Boolean).map(Number));
    const open = list("open"), wide = list("wide");
    el.style.setProperty("--cols", cols);
    el.innerHTML = Array.from({ length: cols * rows }, (_, i) => {
      const state = wide.has(i) ? "wide" : open.has(i) ? "open" : "shut";
      return `<svg viewBox="${EYE_VIEWBOX}" class="${state}">${eyeMarkup("left", state)}</svg>`;
    }).join("");
  }
}

/** The ツ's loop (one period, `ms` long): awake at 0 (the still) and again at the end. It dozes,
 *  a request catches its eye (wide, a small hop), it winks (answered), smiles, and settles. */
export function loop(svg, ms = 4000) {
  const [left, right] = svg.querySelectorAll(".eye");
  const smile = svg.querySelector(".smile");
  const inOut = "cubic-bezier(.65, 0, .35, 1)", out = "cubic-bezier(.16, 1, .3, 1)", settle = "cubic-bezier(.34, 1.4, .64, 1)";
  const eyes = (wink) => [
    { offset: 0, transform: SQUASH(1) },
    { offset: 0.06, transform: SQUASH(1), easing: inOut },
    { offset: 0.16, transform: SQUASH(0.2) },
    { offset: 0.27, transform: SQUASH(0.2), easing: out },
    { offset: 0.32, transform: SQUASH(1.22), easing: settle },
    { offset: 0.40, transform: SQUASH(1) },
    ...(wink ? [
      { offset: 0.46, transform: SQUASH(1), easing: inOut },
      { offset: 0.50, transform: SQUASH(0.12), easing: inOut },
      { offset: 0.56, transform: SQUASH(0.55) },
    ] : [
      { offset: 0.50, transform: SQUASH(1), easing: inOut },
      { offset: 0.56, transform: SQUASH(0.55) },
    ]),
    { offset: 0.76, transform: SQUASH(0.55), easing: inOut },
    { offset: 0.90, transform: SQUASH(1) },
    { offset: 1, transform: SQUASH(1) },
  ];
  const run = { duration: ms, iterations: Infinity };
  left.animate(eyes(false), run);
  right.animate(eyes(true), run);
  smile.animate([
    { offset: 0, transform: "rotate(0deg) scale(1)" },
    { offset: 0.48, transform: "rotate(0deg) scale(1)", easing: settle },
    { offset: 0.58, transform: `${SMILE_UP}` },
    { offset: 0.76, transform: `${SMILE_UP}`, easing: inOut },
    { offset: 0.90, transform: "rotate(0deg) scale(1)" },
    { offset: 1, transform: "rotate(0deg) scale(1)" },
  ], run);
  svg.animate([
    { offset: 0, transform: "translateY(0)" },
    { offset: 0.27, transform: "translateY(0)", easing: out },
    { offset: 0.32, transform: "translateY(-5%)", easing: inOut },
    { offset: 0.40, transform: "translateY(0)" },
    { offset: 1, transform: "translateY(0)" },
  ], run);
}
