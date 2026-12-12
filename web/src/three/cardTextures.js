import * as THREE from "three";
import { CARD_W, CARD_H } from "./cardGeometry.js";

const TEX_W = 2048;
const TEX_H = Math.round(TEX_W * (CARD_H / CARD_W));
const U = TEX_W / CARD_W; // pixels per scene unit
const SANS = '"Instrument Sans", "Helvetica Neue", Arial, sans-serif';

const NUMBER = "9000 2468 1357 0042";
const NUMBER_FONT = `600 ${0.105 * U}px ${SANS}`;
const HIDDEN = 12; // digits that start as dots and are revealed on activation

/** Fixed cells for the card number, so a dot and the digit that replaces it share a spot. */
function numberCells(g) {
  g.font = NUMBER_FONT;
  const w = Math.max(..."0123456789".split("").map((d) => g.measureText(d).width));
  const cells = [];
  let x = 0.26 * U;
  for (const ch of NUMBER) {
    if (ch === " ") { x += w * 0.75; continue; }
    cells.push({ ch, x: x + (w - g.measureText(ch).width) / 2, cx: x + w / 2 });
    x += w + 0.012 * U;
  }
  return cells;
}

const NAME_FONT = `500 ${0.092 * U}px ${SANS}`;
const NAME_SPACING = 0.03 * U;
const NAME_MARGIN = 0.26 * U;

/**
 * Where the ink of each glyph lies on the card, as points in card space (origin at the
 * centre, y up). Used as landing spots for the powder. `glyphs` = [{ ch, x }] in texture
 * pixels; `baseline` is the texture row the text sits on.
 */
function sampleGlyphs(glyphs, font, baseline, perLetter) {
  const h = Math.ceil(0.18 * U), base = Math.round(0.135 * U);
  const c = document.createElement("canvas");
  c.width = TEX_W; c.height = h;
  const g = c.getContext("2d", { willReadFrequently: true });
  g.font = font; g.textBaseline = "alphabetic"; g.fillStyle = "#fff";
  const spans = glyphs.map(({ ch, x }) => { g.fillText(ch, x, base); return [x, x + g.measureText(ch).width]; });
  const data = g.getImageData(0, 0, TEX_W, h).data;
  const top = baseline - base;
  const letters = spans.map(([x0, x1]) => {
    const found = [];
    for (let y = 0; y < h; y += 2) {
      for (let x = Math.max(0, Math.floor(x0) - 2); x < Math.min(TEX_W, Math.ceil(x1) + 2); x += 2) {
        if (data[(y * TEX_W + x) * 4 + 3] > 120) found.push([x, y]);
      }
    }
    const points = [];
    const n = Math.min(perLetter, found.length);
    for (let i = 0; i < n; i++) {
      const [x, y] = found[Math.floor(Math.random() * found.length)];
      points.push([(x / TEX_W - 0.5) * CARD_W, (0.5 - (top + y) / TEX_H) * CARD_H]);
    }
    return { points };
  });
  return { letters, count: glyphs.length };
}

/** The cardholder name, letter by letter. */
export function sampleName(name, perLetter = 260) {
  const label = (name || "").trim().toUpperCase().slice(0, 24);
  const g = document.createElement("canvas").getContext("2d");
  g.font = NAME_FONT;
  const glyphs = [];
  let cx = NAME_MARGIN;
  [...label].forEach((ch) => { glyphs.push({ ch, x: cx }); cx += g.measureText(ch).width + NAME_SPACING; });
  return sampleGlyphs(glyphs, NAME_FONT, TEX_H - NAME_MARGIN, perLetter);
}

/** The twelve hidden digits of the card number (with the name printed beneath them). */
export function sampleNumber(perLetter = 220) {
  const g = document.createElement("canvas").getContext("2d");
  const cells = numberCells(g).slice(0, HIDDEN);
  return sampleGlyphs(cells, NUMBER_FONT, TEX_H - NAME_MARGIN - 0.19 * U, perLetter);
}

function canvas() {
  const c = document.createElement("canvas");
  c.width = TEX_W; c.height = TEX_H;
  const g = c.getContext("2d");
  g.fillStyle = "#000"; g.fillRect(0, 0, TEX_W, TEX_H);
  return [c, g];
}
function spaced(g, text, x, y, spacing, align = "left") {
  // Canvas letter-spacing is not universal, so place glyphs by hand.
  const widths = [...text].map((ch) => g.measureText(ch).width);
  const total = widths.reduce((a, b) => a + b, 0) + spacing * (text.length - 1);
  let cx = align === "right" ? x - total : x;
  g.textAlign = "left";
  [...text].forEach((ch, i) => { g.fillText(ch, cx, y); cx += widths[i] + spacing; });
}

// Red channel = etched marks. Green channel = magnetic stripe.
function drawFront(g, name, reveal, digits) {
  const m = 0.26 * U;
  g.fillStyle = "#f00"; g.strokeStyle = "#f00"; g.textBaseline = "alphabetic";

  // Logo, top left: an original monogram (a ring cut by a meridian) and the wordmark.
  const r = 0.125 * U, lx = m + r, ly = m + r + 0.02 * U;
  g.lineWidth = 0.034 * U;
  g.beginPath(); g.arc(lx, ly, r, 0, Math.PI * 2); g.stroke();
  g.beginPath(); g.ellipse(lx, ly, r * 0.4, r, 0, 0, Math.PI * 2); g.stroke();
  g.font = `600 ${0.27 * U}px ${SANS}`;
  spaced(g, "apex", lx + r + 0.11 * U, ly + 0.085 * U, -0.004 * U);

  // Last four digits, bottom left.
  // Cardholder name sits on the bottom line once there is one; the digits move up to make room.
  const label = (name || "").trim().toUpperCase().slice(0, 24);
  const lift = label ? (reveal ? reveal.lift : 1) : 0;
  // Card number: the first twelve places are dots until activation turns them into digits.
  // `digits` = null (all dots), true (all digits) or twelve opacities during the reveal.
  const ny = TEX_H - m - 0.19 * U * lift;
  const cells = numberCells(g);
  g.textAlign = "left";
  cells.forEach((cell, i) => {
    const a = i >= HIDDEN ? 1 : digits === true ? 1 : digits ? Math.max(0, Math.min(1, digits[i] ?? 0)) : 0;
    if (a < 1) {
      g.globalAlpha = 1 - a;
      g.beginPath(); g.arc(cell.cx, ny - 0.036 * U, 0.013 * U, 0, Math.PI * 2); g.fill();
    }
    if (a > 0) { g.globalAlpha = a; g.fillText(cell.ch, cell.x, ny); }
  });
  g.globalAlpha = 1;
  if (label) {
    // During the engraving each letter has its own opacity; afterwards they are all solid.
    g.font = NAME_FONT;
    let cx = m;
    [...label].forEach((ch, i) => {
      g.globalAlpha = reveal ? Math.max(0, Math.min(1, reveal.alphas[i] ?? 0)) : 1;
      g.fillText(ch, cx, TEX_H - m);
      cx += g.measureText(ch).width + NAME_SPACING;
    });
    g.globalAlpha = 1;
  }

  // Contactless, bottom right.
  g.lineWidth = 0.02 * U; g.lineCap = "round";
  const cx = TEX_W - m - 0.2 * U, cy = TEX_H - m - 0.05 * U;
  for (let i = 0; i < 3; i++) {
    g.beginPath(); g.arc(cx, cy, (0.055 + i * 0.06) * U, -Math.PI / 3.4, Math.PI / 3.4); g.stroke();
  }
}

function drawBack(g, _name, _reveal, digits) {
  // Like the front, the back keeps the number and code hidden until the card is active.
  const open = digits === true;
  const m = 0.24 * U;
  // Stripe.
  g.fillStyle = "#0f0"; g.fillRect(0, 0.2 * U, TEX_W, 0.36 * U);

  g.fillStyle = "#f00"; g.textBaseline = "alphabetic";
  g.font = `500 ${0.125 * U}px "SF Mono", ui-monospace, Menlo, Consolas, monospace`;
  spaced(g, open ? "9000 2468 1357 0042" : "\u2022\u2022\u2022\u2022 \u2022\u2022\u2022\u2022 \u2022\u2022\u2022\u2022 0042", m, 0.98 * U, 0.012 * U);
  g.font = `500 ${0.05 * U}px ${SANS}`;
  spaced(g, "VALID THRU", m, 1.22 * U, 0.014 * U);
  spaced(g, "SECURITY CODE", m + 0.75 * U, 1.22 * U, 0.014 * U);
  g.font = `500 ${0.095 * U}px "SF Mono", ui-monospace, Menlo, Consolas, monospace`;
  spaced(g, "12/31", m, 1.36 * U, 0.01 * U);
  spaced(g, open ? "042" : "\u2022\u2022\u2022", m + 0.75 * U, 1.36 * U, 0.01 * U);
  g.font = `400 ${0.044 * U}px ${SANS}`;
  g.textAlign = "left";
  g.fillText("Concept card for demonstration only. Not a payment instrument.", m, TEX_H - m);
}

function makeTexture(draw) {
  const [c, g] = canvas();
  draw(g, "");
  const t = new THREE.CanvasTexture(c);
  t.anisotropy = 8;
  t.generateMipmaps = true;
  t.minFilter = THREE.LinearMipmapLinearFilter;
  // Redraw once the web font is in, so the etching uses the real typeface.
  let name = "";
  let reveal = null, digits = null;
  const redraw = () => { g.fillStyle = "#000"; g.fillRect(0, 0, TEX_W, TEX_H); draw(g, name, reveal, digits); t.needsUpdate = true; };
  // null = dots, true = full number, array = per-digit opacity while it is being revealed.
  t.userData.setDigits = (next) => { if (next === digits && !Array.isArray(next)) return; digits = next; redraw(); };
  // `partial` = { alphas: per-letter opacity, lift: 0..1 } while the name is being engraved.
  t.userData.setName = (next, partial = null) => {
    if (next === name && !partial && !reveal) return;
    name = next; reveal = partial; redraw();
  };
  if (document.fonts && document.fonts.load) {
    document.fonts.load(`600 20px "Instrument Sans"`).then(redraw).catch(() => {});
  }
  return t;
}

export const createFrontTexture = () => makeTexture(drawFront);
export const createBackTexture = () => makeTexture(drawBack);
