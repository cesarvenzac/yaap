// Yaap's identity, the parts that move (styled in styles.css): the eye
// ribbon, the night band's board and the dithered ツ. Everything is built from the ツ's
// own outline (the #tsu symbol). Nothing here runs on a loop by itself, and
// Reduce Motion stills it.

import { $, $$, reduced, face } from "./common.js";

const SVG = "http://www.w3.org/2000/svg";
const tsu = $("#tsu");
const [rightEye, smile, leftEye] = tsu ? $("path", tsu).getAttribute("d").match(/M[^M]+/g) : [];
const BLUES = ["#C9D9FB", "#8FB0FF", "#3573FF", "#1F4FD6"];

function newFace() {
  const svg = document.createElementNS(SVG, "svg");
  svg.setAttribute("class", "tsu");
  svg.setAttribute("viewBox", tsu.getAttribute("viewBox"));
  svg.setAttribute("aria-hidden", "true");
  svg.innerHTML = [[leftEye, "eye"], [rightEye, "eye"], [smile, "smile"]]
    .map(([d, part]) => `<path class="${part}" fill="currentColor" d="${d}"/>`).join("");
  return svg;
}

const onceInView = (el, run, threshold = 0.5) =>
  new IntersectionObserver(([entry], observer) => {
    if (!entry.isIntersecting) return;
    observer.disconnect();
    run();
  }, { threshold }).observe(el);

// ---------------------------------------------------------------- the ribbon
// The ツ's eye, again and again at its own slant, in four blues: the seam
// under the hero and the footer's top. It drifts right to left only while
// you scroll (a third of the distance), and wraps without a seam. The first
// time it comes into view, its eyes blink one after another, once.
const EYE_STEP = 300; // glyph units between eyes; four eyes make one period
const ribbons = [];
export function ribbon(host, where) {
  const band = document.createElement("div");
  band.className = `ribbon ribbon-${where}`;
  band.setAttribute("aria-hidden", "true");
  const count = 4 * Math.ceil((innerWidth + 600) / 64) + 8;
  const eyes = Array.from({ length: count }, (_, i) =>
    // The step sits on a group: the blink animates the eye's own CSS
    // transform, which would replace a transform attribute on the path.
    `<g transform="translate(${i * EYE_STEP} 0)"><path class="rb-eye" style="--i:${i}" fill="${BLUES[i % 4]}" d="${leftEye}"/></g>`).join("");
  band.innerHTML = `<svg viewBox="63 -724 ${count * EYE_STEP} 340" preserveAspectRatio="xMinYMid meet">${eyes}</svg>`;
  host.prepend(band);
  ribbons.push(band);
  onceInView(band, () => reduced() || band.classList.add("blinking"), 0.9);
  return band;
}

if (leftEye) {
  const hero = $(".hero");
  if (hero) ribbon(hero, "hero");
  const footer = $(".footer");
  if (footer) ribbon(footer, "footer");
}

// The drift: tied to the scroll, so it moves only when you do.
let ticking = false;
const drift = () => {
  ticking = false;
  if (reduced()) return;
  for (const band of ribbons) {
    const svg = band.firstElementChild;
    const period = (band.clientHeight / 340) * EYE_STEP * 4; // four eyes, in pixels
    svg.style.transform = `translateX(${-((scrollY / 3) % period)}px)`;
  }
};
addEventListener("scroll", () => {
  if (ticking) return;
  ticking = true;
  requestAnimationFrame(drift);
}, { passive: true });

// ---------------------------------------------------------------- the board
// In the night band: a checkerboard in two night blues, the whole height of
// the band on its right, fading out to the left. Its pieces are faces. As
// the band comes into view they appear one by one, then take turns moving
// diagonally like checkers pieces, staying on the lighter squares; one jumps
// another, which flinches; a face that lands on a lit square lights up and
// smiles. It plays once, about four seconds, and then the board is still.
// With Reduce Motion the pieces are simply where they end up.
const COLUMNS = 10, ROWS = 7;
const LIT = [[7, 2], [6, 5]]; // [column, row]: the blue squares
const EYES = [[9, 1], [4, 2], [3, 3], [8, 4]]; // on the darker squares, where no piece goes
const PIECES = [[6, 1], [9, 2], [5, 4], [7, 4], [8, 5]];
const MOVES = [[1, 8, 3], [2, 6, 3], [0, 7, 2], [4, 9, 4], [3, 6, 5], [1, 7, 4], [2, 8, 5]]; // [piece, to column, to row]
const MOVE = "cubic-bezier(.77, 0, .175, 1)"; // on-screen movement: ease in and out
const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const at = ([column, row]) => `translate(${column * 100}%, ${row * 100}%)`;
const same = (a, b) => a[0] === b[0] && a[1] === b[1];

function board(host) {
  const grid = document.createElement("div");
  grid.className = "mosaic";
  grid.setAttribute("aria-hidden", "true");
  for (let i = 0; i < COLUMNS * ROWS; i++) {
    const cell = [i % COLUMNS, Math.floor(i / COLUMNS)];
    const square = document.createElement("i");
    square.className = (cell[0] + cell[1]) % 2 ? "b" : "a";
    if (LIT.some((lit) => same(lit, cell))) square.classList.add("blue");
    if (EYES.some((eye) => same(eye, cell))) square.innerHTML = `<span class="eye-shape"></span>`;
    grid.append(square);
  }
  const layer = document.createElement("div");
  layer.className = "pieces";
  const pieces = PIECES.map((cell) => {
    const piece = document.createElement("span");
    piece.className = "piece";
    piece.cell = cell;
    piece.style.transform = at(cell);
    piece.append(newFace());
    layer.append(piece);
    return piece;
  });
  grid.append(layer);
  host.append(grid);

  if (reduced()) {
    for (const [index, column, row] of MOVES) pieces[index].cell = [column, row];
    for (const piece of pieces) settle(piece);
    return;
  }
  onceInView(grid, () => play(pieces), 0.4);
}

/** Shows a piece where it stands, lit if it stands on a blue square. */
function settle(piece) {
  piece.style.transform = at(piece.cell);
  piece.style.opacity = "1";
  piece.classList.toggle("lit", LIT.some((lit) => same(lit, piece.cell)));
}

async function play(pieces) {
  for (const piece of pieces) {
    settle(piece);
    piece.animate([{ opacity: 0, transform: `${at(piece.cell)} translateY(14%) scale(.9)` }, { opacity: 1, transform: at(piece.cell) }],
      { duration: 280, easing: "cubic-bezier(.23, 1, .32, 1)" });
    await wait(110);
  }
  await wait(420);
  for (const [index, column, row] of MOVES) {
    const piece = pieces[index];
    const from = piece.cell, to = [column, row];
    const jump = Math.abs(to[0] - from[0]) === 2;
    const middle = [(from[0] + to[0]) / 2, (from[1] + to[1]) / 2];
    const duration = jump ? 560 : 380;
    piece.cell = to;
    piece.style.transform = at(to);
    const hop = piece.animate([
      { transform: `${at(from)} scale(1)` },
      { transform: `${at(middle)} scale(${jump ? 1.22 : 1.1})` },
      { transform: `${at(to)} scale(1)` },
    ], { duration, easing: MOVE });
    if (jump) {
      const jumped = pieces.find((other) => same(other.cell, middle));
      if (jumped) setTimeout(() => face(jumped.firstElementChild, "alert"), duration * 0.35);
    }
    await hop.finished.catch(() => {});
    settle(piece);
    if (piece.classList.contains("lit")) face(piece.firstElementChild, "happy");
    await wait(90);
  }
  await wait(160);
  face(pieces[MOVES[MOVES.length - 1][0]].firstElementChild, "wink");
}

for (const note of $$(".free-note")) board(note.closest(".night-demo, .section") || note);

// ---------------------------------------------------------------- the dither
// The page heads: the ツ, blurred into light, then drawn as an ordered (Bayer)
// dither of Yaap-blue dots, a pixel every 3 px, under a gradient and a fine
// grain. Drawn in the page, nothing downloaded.
const BAYER = [0, 32, 8, 40, 2, 34, 10, 42, 48, 16, 56, 24, 50, 18, 58, 26, 12, 44, 4, 36, 14, 46, 6, 38, 60, 28, 52, 20, 62, 30, 54, 22,
  3, 35, 11, 43, 1, 33, 9, 41, 51, 19, 59, 27, 49, 17, 57, 25, 15, 47, 7, 39, 13, 45, 5, 37, 63, 31, 55, 23, 61, 29, 53, 21];
function dither(canvas) {
  const scale = 3;
  const w = Math.max(1, Math.round(canvas.clientWidth / scale));
  const h = Math.max(1, Math.round(canvas.clientHeight / scale));
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext("2d", { willReadFrequently: true });
  // The light: the whole ツ, big at the right, blurred soft.
  const [vx, vy, vw, vh] = tsu.getAttribute("viewBox").split(" ").map(Number);
  const size = h * 1.05;
  ctx.save();
  ctx.filter = `blur(${Math.round(h / 16)}px)`;
  ctx.translate(w - size * 1.02, h * 0.5 - size * 0.5);
  ctx.scale(size / vw, size / vh);
  ctx.translate(-vx, -vy);
  ctx.fillStyle = "#fff";
  ctx.fill(new Path2D($("path", tsu).getAttribute("d")));
  ctx.restore();
  // A wash from the right, so the dots thin out toward the words.
  const wash = ctx.createLinearGradient(w * 0.35, 0, w, 0);
  wash.addColorStop(0, "rgba(255,255,255,0)");
  wash.addColorStop(1, "rgba(255,255,255,.35)");
  ctx.fillStyle = wash;
  ctx.fillRect(0, 0, w, h);
  // Dots where the light is brighter than the Bayer threshold.
  const image = ctx.getImageData(0, 0, w, h);
  const px = image.data;
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const k = (y * w + x) * 4;
      const light = px[k + 3] / 255; // how much of the white landed here
      const on = light > (BAYER[(y % 8) * 8 + (x % 8)] + 0.5) / 64;
      px[k] = 0x35; px[k + 1] = 0x73; px[k + 2] = 0xFF; px[k + 3] = on ? 255 : 0;
    }
  }
  ctx.putImageData(image, 0, 0);
}
if (tsu) {
  for (const head of $$(".page-head")) {
    const canvas = document.createElement("canvas");
    canvas.className = "dither";
    canvas.setAttribute("aria-hidden", "true");
    head.prepend(canvas);
    const draw = () => canvas.clientWidth && dither(canvas);
    new ResizeObserver(draw).observe(canvas);
  }
}
