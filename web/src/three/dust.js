import * as THREE from "three";
import { CARD_HALF_DEPTH } from "./cardGeometry.js";

/** Seconds the chip warms up before the first grain leaves it. */
export const DUST_LEAD = 0.45;
/** Longest flight of a single grain, in seconds. */
export const DUST_TRAVEL = 1.05;

// One source, one path: every grain leaves the chip, drops to the name line and runs
// along it to its place, so the name is laid down like a thread of powdered metal.
const VERT = /* glsl */ `
  attribute vec3 aStart;
  attribute vec3 aTarget;
  attribute float aDepart;
  attribute float aSeed;
  uniform float uT;
  uniform float uScale;
  varying float vAlpha;
  varying float vHot;
  void main() {
    float travel = ${(DUST_TRAVEL - 0.2).toFixed(2)} + aSeed * 0.2;
    float k = clamp((uT - aDepart) / travel, 0.0, 1.0);
    float e = k * k * (3.0 - 2.0 * k);
    // Quadratic curve: out of the chip, down to the baseline, then along it.
    float spread = aSeed - 0.5;
    vec3 c = vec3(mix(aTarget.x, aStart.x, 0.62) + spread * 0.10, aTarget.y + spread * 0.09, aTarget.z + 0.07);
    vec3 p = mix(mix(aStart, c, e), mix(c, aTarget, e), e);
    float mid = sin(k * 3.14159);
    p.xy += 0.012 * mid * vec2(sin(uT * 3.1 + aSeed * 31.0), cos(uT * 2.7 + aSeed * 17.0));

    float arrived = uT - aDepart - travel;
    float born = smoothstep(0.0, 0.12, k);
    float gone = 1.0 - smoothstep(0.05, 0.5, arrived);
    vHot = smoothstep(-0.08, 0.0, arrived) * (1.0 - smoothstep(0.0, 0.35, arrived));
    vAlpha = born * gone;

    vec4 mv = modelViewMatrix * vec4(p, 1.0);
    gl_Position = projectionMatrix * mv;
    gl_PointSize = max(1.2, uScale * mix(0.017, 0.010, e) * (0.75 + 0.5 * fract(aSeed * 7.3)) / -mv.z);
  }
`;
const FRAG = /* glsl */ `
  uniform vec3 uColor;
  varying float vAlpha;
  varying float vHot;
  void main() {
    float d = length(gl_PointCoord - 0.5);
    float a = smoothstep(0.5, 0.15, d);
    vec3 col = mix(uColor, vec3(1.0), 0.35 + 0.65 * vHot);
    gl_FragColor = vec4(col, a * vAlpha * (0.55 + 0.45 * vHot));
  }
`;

const TINTS = [[0.86, 0.90, 1.0], [1.0, 0.80, 0.58], [0.66, 1.0, 0.88]];

export function createDust() {
  const material = new THREE.ShaderMaterial({
    vertexShader: VERT, fragmentShader: FRAG,
    uniforms: { uT: { value: 0 }, uScale: { value: 800 }, uColor: { value: new THREE.Vector3(1, 1, 1) } },
    transparent: true, depthTest: false, depthWrite: false, blending: THREE.AdditiveBlending,
  });
  const points = new THREE.Points(new THREE.BufferGeometry(), material);
  points.frustumCulled = false;
  points.visible = false;
  points.renderOrder = 10;
  return points;
}

/**
 * One grain per sampled point of every letter, released from the chip in reading order.
 * `chip` = { x, y, w, h } in card space.
 */
export function fillDust(points, sample, stagger, chip, materialId) {
  const start = [], target = [], depart = [], seed = [];
  sample.letters.forEach((letter, i) => {
    letter.points.forEach(([x, y]) => {
      start.push(chip.x + (Math.random() - 0.5) * chip.w * 0.7, chip.y + (Math.random() - 0.5) * chip.h * 0.7, CARD_HALF_DEPTH + 0.012);
      target.push(x, y, CARD_HALF_DEPTH + 0.004);
      depart.push(DUST_LEAD + i * stagger + Math.random() * stagger * 1.1);
      seed.push(Math.random());
    });
  });
  const g = new THREE.BufferGeometry();
  g.setAttribute("position", new THREE.Float32BufferAttribute(target, 3));
  g.setAttribute("aStart", new THREE.Float32BufferAttribute(start, 3));
  g.setAttribute("aTarget", new THREE.Float32BufferAttribute(target, 3));
  g.setAttribute("aDepart", new THREE.Float32BufferAttribute(depart, 1));
  g.setAttribute("aSeed", new THREE.Float32BufferAttribute(seed, 1));
  points.geometry.dispose();
  points.geometry = g;
  points.material.uniforms.uT.value = 0;
  points.material.uniforms.uColor.value.set(...(TINTS[materialId] || TINTS[0]));
}
