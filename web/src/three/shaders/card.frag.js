import { COMMON } from "./common.glsl.js";

export const CARD_FRAG = /* glsl */ `
precision highp float;
uniform float uTime;
uniform int uFrom;
uniform int uTo;
uniform float uProg;
uniform sampler2D uFront;
uniform sampler2D uBack;
uniform vec2 uSize;
uniform float uCharge;   // 0..1 while the user holds to activate
uniform float uFlash;    // brief white-out at the moment of activation
uniform float uRipple;   // 0..1 ring travelling out from the chip
uniform vec2 uChipPos;
varying vec3 vPos;
varying vec3 vObjN;
varying vec3 vN;
varying vec3 vT;
varying vec3 vB;
varying vec3 vWorld;
${COMMON}

vec3 bend(vec3 N, vec2 g, float amount) {
  return normalize(N + (vT * g.x + vB * g.y) * amount);
}

// Each finish is a four-stop tone ramp (display space): shadow, body, light, highlight.
void palette(int id, out vec3 c0, out vec3 c1, out vec3 c2, out vec3 c3) {
  if (id == 0) {        // Graphite: neutral silver-grey
    c0 = vec3(0.115, 0.122, 0.140); c1 = vec3(0.400, 0.418, 0.455); c2 = vec3(0.745, 0.762, 0.800); c3 = vec3(0.965, 0.972, 0.990);
  } else if (id == 1) { // Ember: burnt orange into apricot
    c0 = vec3(0.470, 0.085, 0.020); c1 = vec3(0.945, 0.315, 0.070); c2 = vec3(1.000, 0.590, 0.300); c3 = vec3(1.000, 0.905, 0.790);
  } else {              // Jade: deep teal into mint
    c0 = vec3(0.012, 0.205, 0.190); c1 = vec3(0.035, 0.575, 0.500); c2 = vec3(0.370, 0.850, 0.735); c3 = vec3(0.870, 1.000, 0.950);
  }
}
vec3 ramp(float x, vec3 c0, vec3 c1, vec3 c2, vec3 c3) {
  x = clamp(x, 0.0, 1.0);
  vec3 c = mix(c0, c1, smoothstep(0.0, 0.42, x));
  c = mix(c, c2, smoothstep(0.42, 0.76, x));
  return mix(c, c3, smoothstep(0.76, 1.0, x));
}

// Silk: the surface is treated as satin drawn into a few broad folds. Along each fold the
// tone climbs slowly to a bright ridge, then drops into shadow across a soft crease.
// The folds drift with time and slide with the viewing angle, the way a sheen moves
// across real fabric or anodised metal when you tilt it.
vec3 silk(int id, vec2 p, vec3 N, vec3 V, float t) {
  vec3 c0, c1, c2, c3;
  palette(id, c0, c1, c2, c3);
  float seed = float(id) * 2.37;
  vec3 vt = vec3(dot(V, vT), dot(V, vB), max(dot(V, N), 0.3));

  // Slow, large-scale bending of the fold lines so they are never ruler-straight.
  vec2 w = 0.44 * vec2(sin(p.y * 0.85 + t * 0.22 + seed), sin(p.x * 0.65 - t * 0.18 + seed * 1.7))
         + 0.12 * vec2(sin(p.y * 2.1 - t * 0.15 + seed * 3.0), cos(p.x * 1.8 + t * 0.20));
  vec2 pw = p + w;
  float shift = dot(vt.xy, vec2(0.95, 0.55)) * 0.75;

  // Primary fold: one and a half creases across the card, on the diagonal.
  float s1 = dot(pw, vec2(0.78, 0.62)) * 0.38 + pw.x * pw.y * 0.035 + shift + t * 0.025 + seed + 0.30;
  float f1 = fract(s1);
  float crease = 1.0 - smoothstep(0.84, 1.0, f1);
  float fold = pow(f1, 1.45) * crease;
  // Secondary fold: broader, softer, crossing the first.
  float s2 = dot(pw, vec2(-0.45, 0.89)) * 0.27 - shift * 0.6 - t * 0.018 + seed * 0.5;
  float cross2 = 0.5 + 0.5 * sin(6.28318 * s2);

  float x = 0.17 + 0.60 * fold + 0.27 * cross2 * cross2;
  x += 0.05 * (p.y - p.x * 0.6);            // key light from the upper left
  x += pow(1.0 - vt.z, 3.0) * 0.28;         // grazing angles lift toward the highlight

  if (id == 0) {
    // Graphite is metal, not lacquer: a fine horizontal brushing breaks up the ramp.
    x += (vnoise(vec2(p.x * 1.6, p.y * 230.0)) - 0.5) * 0.045;
  }
  vec3 col = ramp(x, c0, c1, c2, c3);

  // A thin bright lip rides the top of each crease.
  col += c3 * smoothstep(0.70, 0.86, f1) * crease * 0.09;

  // The studio still plays across the surface as the card turns.
  float e = dot(envR(reflect(-V, N), 0.35), vec3(0.33));
  col *= 0.90 + (id == 0 ? 0.55 : 0.32) * e;
  return col;
}

vec3 edgeTint(int id) {
  vec3 c0, c1, c2, c3;
  palette(id, c0, c1, c2, c3);
  return mix(c2, vec3(1.0), 0.35);
}

void main() {
  vec3 N = normalize(vN);
  vec3 V = normalize(cameraPosition - vWorld);
  bool front = vObjN.z > 0.0;
  vec2 uv = vPos.xy / uSize + 0.5;
  if (!front) uv.x = 1.0 - uv.x;
  vec2 p = front ? vPos.xy : vec2(-vPos.x, vPos.y) + vec2(7.0, 3.0);

  float isFace = smoothstep(0.80, 0.985, abs(vObjN.z));
  vec4 mk = front ? texture2D(uFront, uv) : texture2D(uBack, uv);
  float mark = smoothstep(0.03, 0.55, mk.r) * isFace; // firm up thin strokes that mipmapping softens

  vec3 col; vec3 rim;
  if (uProg <= 0.0) { col = silk(uFrom, p, N, V, uTime); rim = edgeTint(uFrom); }
  else if (uProg >= 1.0) { col = silk(uTo, p, N, V, uTime); rim = edgeTint(uTo); }
  else {
    // The new finish washes across the card behind a soft, bright front.
    float s = uv.x * 0.72 + (1.0 - uv.y) * 0.28 + (fbm(p * 1.2 + uTime * 0.05) - 0.5) * 0.16;
    float edge = mix(-0.25, 1.25, uProg);
    float k = smoothstep(edge - 0.09, edge + 0.09, s);
    col = mix(silk(uTo, p, N, V, uTime), silk(uFrom, p, N, V, uTime), k);
    col += vec3(1.0) * exp(-pow((s - edge) / 0.05, 2.0)) * 0.30 * isFace;
    rim = mix(edgeTint(uTo), edgeTint(uFrom), k);
  }

  // Activation. While held, light fills the card from the left behind a bright front;
  // the part not yet reached sits dimmed, waiting.
  float on = smoothstep(0.0, 0.06, uCharge);
  if (on > 0.0) {
    float sweep = uv.x * 0.82 + (1.0 - uv.y) * 0.18;
    float lead = mix(-0.12, 1.12, uCharge);
    float filled = 1.0 - smoothstep(lead - 0.05, lead + 0.05, sweep);
    col = mix(col, col * mix(0.50, 1.10, filled), on);
    col += vec3(1.0) * exp(-pow((sweep - lead) / 0.02, 2.0)) * 0.80 * on * isFace;
    col += vec3(1.0) * exp(-pow((sweep - lead + 0.06) / 0.07, 2.0)) * 0.16 * on * isFace;
  }
  // At the moment it takes, a ring of light runs out from the chip.
  if (uRipple > 0.0 && uRipple < 1.0 && front) {
    float d = length(vPos.xy - uChipPos);
    float ring = exp(-pow((d - uRipple * 4.4) / 0.10, 2.0)) + 0.5 * exp(-pow((d - uRipple * 4.4 + 0.35) / 0.22, 2.0));
    col += vec3(1.0) * ring * (1.0 - uRipple) * 0.55 * isFace;
  }
  col = mix(col, vec3(1.0), uFlash * 0.9);

  // Printed marks: opaque white ink. Magnetic stripe: matte black.
  col = mix(col, vec3(0.985, 0.985, 0.99), mark * 0.94);
  col = mix(col, vec3(0.045, 0.045, 0.05) + dot(envR(reflect(-V, N), 0.4), vec3(0.33)) * 0.05, mk.g * isFace);
  col += (hash21(gl_FragCoord.xy) - 0.5) * 0.012; // a breath of grain; also hides banding

  // Bevels and edge: polished metal in the tone of the finish.
  vec3 edgeCol = finish(env(reflect(-V, N)) * rim * 1.5 + rim * 0.05, gl_FragCoord.xy);
  gl_FragColor = vec4(mix(edgeCol, col, isFace), 1.0);
}
`;

export const CHIP_FRAG = /* glsl */ `
precision highp float;
uniform vec2 uChipSize;
uniform float uGlow;
varying vec3 vPos;
varying vec3 vObjN;
varying vec3 vN;
varying vec3 vWorld;
varying vec3 vT;
varying vec3 vB;
${COMMON}

float sdRoundBox(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
void main() {
  vec3 N = normalize(vN);
  vec3 V = normalize(cameraPosition - vWorld);
  vec2 p = vPos.xy / (uChipSize * 0.5);
  // Contact pad layout: a centre pad, with traces running out to the edges.
  float w = 0.035;
  float pad = abs(sdRoundBox(p, vec2(0.40, 0.46), 0.16)) - w;
  float hl = max(abs(abs(p.y) - 0.30) - w, 0.40 - abs(p.x));
  float vl = max(abs(p.x) - w, 0.46 - abs(p.y));
  float groove = 1.0 - smoothstep(0.0, 0.03, min(pad, min(hl, vl)));
  groove *= step(0.5, vObjN.z);

  // Fine horizontal brushing.
  float brush = (vnoise(vec2(p.x * 3.0, p.y * 140.0)) - 0.5) * 0.05;
  // Each pad is very slightly pillowed, which is what gives a real chip its soft gradients.
  vec3 n = normalize(N + vB * brush + (vT * p.x * 0.30 + vB * p.y * 0.38) * step(0.5, vObjN.z));
  vec3 e = envR(reflect(-V, n), 0.10);
  vec3 metal = vec3(0.93, 0.945, 0.97);
  vec3 c = e * metal * 2.6 + metal * 0.10;
  c = mix(c, c * 0.45 + vec3(0.03), groove);
  // Powered: the traces light first, then the pads warm up.
  c += vec3(1.0, 0.93, 0.80) * uGlow * (0.30 + 1.3 * groove);
  gl_FragColor = vec4(finish(c, gl_FragCoord.xy), 1.0);
}
`;
