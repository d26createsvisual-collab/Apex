import * as THREE from "three";

// ISO/IEC 7810 ID-1 proportions (85.60 x 53.98 mm), in scene units.
export const CARD_W = 3.2;
export const CARD_H = CARD_W / (85.6 / 53.98);
const CORNER = CARD_W * (3.18 / 85.6) * 1.15;
const BEVEL = 0.012;
const CORE = 0.02; // flat part of the edge between the two bevels
export const CARD_HALF_DEPTH = CORE / 2 + BEVEL;

function roundedRect(w, h, r) {
  const s = new THREE.Shape();
  const x = -w / 2, y = -h / 2;
  s.moveTo(x + r, y);
  s.lineTo(x + w - r, y);
  s.absarc(x + w - r, y + r, r, -Math.PI / 2, 0, false);
  s.lineTo(x + w, y + h - r);
  s.absarc(x + w - r, y + h - r, r, 0, Math.PI / 2, false);
  s.lineTo(x + r, y + h);
  s.absarc(x + r, y + h - r, r, Math.PI / 2, Math.PI, false);
  s.lineTo(x, y + r);
  s.absarc(x + r, y + r, r, Math.PI, Math.PI * 1.5, false);
  return s;
}

/** A solid card: extruded rounded rectangle with a rounded bevel on both faces. */
export function createCardGeometry() {
  // The bevel grows the outline, so the shape is inset by the same amount.
  const shape = roundedRect(CARD_W - BEVEL * 2, CARD_H - BEVEL * 2, CORNER - BEVEL);
  const geo = new THREE.ExtrudeGeometry(shape, {
    depth: CORE,
    bevelEnabled: true,
    bevelThickness: BEVEL,
    bevelSize: BEVEL,
    bevelSegments: 5,
    curveSegments: 28,
  });
  geo.translate(0, 0, -CORE / 2);
  geo.computeVertexNormals();
  return geo;
}

export const CHIP_W = 0.43;
export const CHIP_H = 0.335;
export function createChipGeometry() {
  const b = 0.004;
  const geo = new THREE.ExtrudeGeometry(roundedRect(CHIP_W - b * 2, CHIP_H - b * 2, 0.055), {
    depth: 0.003,
    bevelEnabled: true,
    bevelThickness: b,
    bevelSize: b,
    bevelSegments: 3,
    curveSegments: 12,
  });
  geo.computeVertexNormals();
  return geo;
}
