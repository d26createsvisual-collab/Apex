// Shared GLSL: noise, the liquid flow field and the procedural studio the card reflects.
// All shader code in this project is original, written from standard techniques
// (iterated sine domain warping, analytic area lights, cosine palettes, thin-film phase).
export const COMMON = /* glsl */ `
uniform vec3 uEnvTint;

float hash21(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}
float vnoise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
             mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
  float a = 0.5, s = 0.0;
  for (int i = 0; i < 4; i++) { s += a * vnoise(p); p = p * 2.03 + vec2(17.1, 9.2); a *= 0.5; }
  return s;
}

// Iterated sine warp: each pass bends the coordinates by the previous pass, which
// produces the folded, viscous shapes of moving liquid without any texture lookups.
vec2 flow(vec2 p, float t) {
  for (int i = 1; i < 6; i++) {
    float f = float(i);
    p.x += 0.55 / f * sin(f * 1.5 * p.y + t + f * 1.3);
    p.y += 0.55 / f * cos(f * 1.5 * p.x + t * 0.8 + f * 2.1);
  }
  return p;
}

// A rectangular softbox seen in direction d. L points at its centre. Brighter in the
// middle than at the rim, like a real diffuser, so mirror reflections carry a gradient.
float softbox(vec3 d, vec3 L, vec3 up, vec2 size, float soft) {
  float nd = dot(d, L);
  vec3 T = normalize(cross(up, L));
  vec3 B = cross(L, T);
  vec2 p = vec2(dot(d, T), dot(d, B)) / max(nd, 1e-3);
  vec2 q = abs(p) - size;
  float dist = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
  float core = 1.0 - 0.5 * smoothstep(0.0, 1.0, length(p / size));
  return (1.0 - smoothstep(-soft, soft, dist)) * core * step(0.0, nd);
}

// The studio: a dark room with four softboxes, a ceiling glow and a faint horizon,
// evaluated analytically so reflections stay perfectly smooth at any zoom.
// r is surface roughness: it widens every light and dims it to conserve energy.
vec3 envR(vec3 d, float r) {
  float k = 1.0 / (1.0 + r * 3.0);
  vec3 c = mix(vec3(0.006, 0.007, 0.010), vec3(0.045, 0.05, 0.06), smoothstep(-0.7, 0.8, d.y));
  c += vec3(0.15, 0.16, 0.185) * pow(max(d.y * 0.5 + 0.5, 0.0), 4.0);                                          // ceiling glow
  c += vec3(0.07, 0.075, 0.09) * pow(max(d.z, 0.0), 3.0);                                                      // room behind the camera
  c += k * vec3(1.00, 0.98, 0.96) * 1.7 * softbox(d, normalize(vec3(-0.20, 0.78, 0.60)), vec3(0.0, 0.0, 1.0), vec2(1.20, 0.22), 0.14 + r); // overhead key
  c += k * vec3(0.72, 0.82, 1.00) * 0.9 * softbox(d, normalize(vec3(-0.95, 0.05, 0.30)), vec3(0.0, 1.0, 0.0), vec2(0.16, 0.90), 0.16 + r); // tall cool fill, left
  c += k * vec3(1.00, 0.93, 0.84) * 1.4 * softbox(d, normalize(vec3(0.90, 0.22, 0.38)), vec3(0.0, 1.0, 0.0), vec2(0.07, 0.85), 0.07 + r);  // thin warm rim, right
  c += k * vec3(0.50, 0.55, 0.66) * 0.40 * softbox(d, normalize(vec3(0.10, -0.80, 0.60)), vec3(0.0, 0.0, 1.0), vec2(1.40, 0.30), 0.30 + r); // low bounce
  c += vec3(0.10, 0.11, 0.13) * exp(-pow(d.y / (0.12 + r * 0.3), 2.0)) * 0.5;                                  // horizon line
  // A ring of tall panels around the room, separated by black flags. On a mirror this is
  // what breaks reflections into alternating light and dark bands.
  float az = atan(d.x, d.z);
  float panels = smoothstep(0.15 - r, 0.55 + r, sin(az * 4.0 + 0.6)) * smoothstep(-0.10 - r, 0.08 + r, d.y) * (1.0 - smoothstep(0.42 - r, 0.62 + r, d.y));
  c += k * vec3(0.42, 0.44, 0.48) * panels;
  c *= 0.35 + 0.65 * smoothstep(-0.55, 0.05, d.y);                                                            // the floor falls to black
  return c * uEnvTint;
}
vec3 env(vec3 d) { return envR(d, 0.0); }

vec3 aces(vec3 x) {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}
vec3 finish(vec3 c, vec2 fragCoord) {
  c = pow(aces(c), vec3(1.0 / 2.2));
  c += (hash21(fragCoord) - 0.5) / 255.0; // dither away banding in the dark gradients
  return c;
}
`;

export const CARD_VERT = /* glsl */ `
varying vec3 vPos;
varying vec3 vObjN;
varying vec3 vN;
varying vec3 vT;
varying vec3 vB;
varying vec3 vWorld;
void main() {
  vPos = position;
  vObjN = normal;
  mat3 m = mat3(modelMatrix);
  vN = normalize(m * normal);
  vT = normalize(m * vec3(1.0, 0.0, 0.0));
  vB = normalize(m * vec3(0.0, 1.0, 0.0));
  vec4 w = modelMatrix * vec4(position, 1.0);
  vWorld = w.xyz;
  gl_Position = projectionMatrix * viewMatrix * w;
}
`;
