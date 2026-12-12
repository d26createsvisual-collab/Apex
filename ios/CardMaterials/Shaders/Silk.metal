//
//  Silk.metal
//  The card's surface, as a SwiftUI colour-effect shader (iOS 17+).
//
//  The surface is treated as satin drawn into a few broad folds. Along each fold the tone
//  climbs slowly to a bright ridge, then drops into shadow across a soft crease. The folds
//  drift with time and slide with the viewing angle, the way a sheen moves across real
//  fabric or anodised metal when it is tilted. Original code; no third-party shader source.
//

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// Card size in shader units (ISO ID-1 proportions).
constant float CARD_W = 3.2;
constant float CARD_H = 2.018;

struct Palette {
    float3 c0; // shadow
    float3 c1; // body
    float3 c2; // light
    float3 c3; // highlight
};

static float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

static float vnoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + float2(1.0, 0.0));
    float c = hash21(i + float2(0.0, 1.0));
    float d = hash21(i + float2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

static Palette paletteFor(int id) {
    Palette p;
    if (id == 0) {          // Graphite: neutral silver-grey
        p.c0 = float3(0.115, 0.122, 0.140); p.c1 = float3(0.400, 0.418, 0.455);
        p.c2 = float3(0.745, 0.762, 0.800); p.c3 = float3(0.965, 0.972, 0.990);
    } else if (id == 1) {   // Ember: burnt orange into apricot
        p.c0 = float3(0.470, 0.085, 0.020); p.c1 = float3(0.945, 0.315, 0.070);
        p.c2 = float3(1.000, 0.590, 0.300); p.c3 = float3(1.000, 0.905, 0.790);
    } else {                // Jade: deep teal into mint
        p.c0 = float3(0.012, 0.205, 0.190); p.c1 = float3(0.035, 0.575, 0.500);
        p.c2 = float3(0.370, 0.850, 0.735); p.c3 = float3(0.870, 1.000, 0.950);
    }
    return p;
}

static float3 ramp(float x, Palette p) {
    x = clamp(x, 0.0, 1.0);
    float3 c = mix(p.c0, p.c1, smoothstep(0.0, 0.42, x));
    c = mix(c, p.c2, smoothstep(0.42, 0.76, x));
    return mix(c, p.c3, smoothstep(0.76, 1.0, x));
}

// p: position on the card in shader units, origin at the centre, y up.
// view: how far the face is turned from the viewer (sin of yaw, sin of pitch).
static float3 silkColor(int id, float2 p, float2 view, float t) {
    Palette pal = paletteFor(id);
    float seed = float(id) * 2.37;
    float facing = sqrt(max(1.0 - dot(view, view), 0.09));

    // Slow, large-scale bending of the fold lines so they are never ruler-straight.
    float2 w = 0.44 * float2(sin(p.y * 0.85 + t * 0.22 + seed), sin(p.x * 0.65 - t * 0.18 + seed * 1.7))
             + 0.12 * float2(sin(p.y * 2.1 - t * 0.15 + seed * 3.0), cos(p.x * 1.8 + t * 0.20));
    float2 pw = p + w;
    float shift = dot(view, float2(0.95, 0.55)) * 0.75;

    // Primary fold: one and a half creases across the card, on the diagonal.
    float s1 = dot(pw, float2(0.78, 0.62)) * 0.38 + pw.x * pw.y * 0.035 + shift + t * 0.025 + seed + 0.30;
    float f1 = fract(s1);
    float crease = 1.0 - smoothstep(0.84, 1.0, f1);
    float fold = pow(f1, 1.45) * crease;
    // Secondary fold: broader, softer, crossing the first.
    float s2 = dot(pw, float2(-0.45, 0.89)) * 0.27 - shift * 0.6 - t * 0.018 + seed * 0.5;
    float cross2 = 0.5 + 0.5 * sin(6.28318 * s2);

    float x = 0.17 + 0.60 * fold + 0.27 * cross2 * cross2;
    x += 0.05 * (p.y - p.x * 0.6);              // key light from the upper left
    x += pow(1.0 - facing, 3.0) * 0.28;         // grazing angles lift toward the highlight

    if (id == 0) {
        // Graphite is metal, not lacquer: a fine horizontal brushing breaks up the ramp.
        x += (vnoise(float2(p.x * 1.6, p.y * 230.0)) - 0.5) * 0.045;
    }
    float3 col = ramp(x, pal);

    // A thin bright lip rides the top of each crease.
    col += pal.c3 * smoothstep(0.70, 0.86, f1) * crease * 0.09;

    // A broad studio highlight that travels across the face as the card turns.
    float band = dot(p, float2(0.50, 0.30)) - view.x * 3.2 - view.y * 2.2;
    float sheen = exp(-(band * band) / 1.6);
    col *= 0.93 + (id == 0 ? 0.30 : 0.18) * sheen;
    return col;
}

[[ stitchable ]] half4 silk(float2 position, half4 color,
                            float2 size, float time,
                            float fromId, float toId, float progress,
                            float2 view, float charge, float flash, float ripple,
                            float2 chip, float isBack) {
    float2 uv = position / size;                                   // 0...1, y down
    float2 p = float2((uv.x - 0.5) * CARD_W, (0.5 - uv.y) * CARD_H);
    bool back = isBack > 0.5;
    if (back) { p = float2(-p.x, p.y) + float2(7.0, 3.0); }

    int a = int(fromId + 0.5);
    int b = int(toId + 0.5);
    float3 col;
    if (progress <= 0.0) {
        col = silkColor(a, p, view, time);
    } else if (progress >= 1.0) {
        col = silkColor(b, p, view, time);
    } else {
        // The new finish washes across the card behind a soft, bright front.
        float s = uv.x * 0.72 + uv.y * 0.28 + 0.05 * sin(p.y * 3.1 + p.x * 1.7 + time * 0.3);
        float edge = mix(-0.25, 1.25, progress);
        float k = smoothstep(edge - 0.09, edge + 0.09, s);
        col = mix(silkColor(b, p, view, time), silkColor(a, p, view, time), k);
        float d = (s - edge) / 0.05;
        col += float3(1.0) * exp(-d * d) * 0.30;
    }

    // Activation. While held, light fills the card from the left behind a bright front;
    // the part not yet reached sits dimmed, waiting.
    float on = smoothstep(0.0, 0.06, charge);
    if (on > 0.0) {
        float sweep = uv.x * 0.82 + uv.y * 0.18;
        float lead = mix(-0.12, 1.12, charge);
        float filled = 1.0 - smoothstep(lead - 0.05, lead + 0.05, sweep);
        col = mix(col, col * mix(0.50, 1.10, filled), on);
        float d1 = (sweep - lead) / 0.02;
        float d2 = (sweep - lead + 0.06) / 0.07;
        col += float3(1.0) * (exp(-d1 * d1) * 0.80 + exp(-d2 * d2) * 0.16) * on;
    }
    // At the moment it takes, a ring of light runs out from the chip.
    if (ripple > 0.0 && ripple < 1.0 && !back) {
        float2 q = float2((uv.x - chip.x) * CARD_W, (uv.y - chip.y) * CARD_H);
        float dist = length(q);
        float r1 = (dist - ripple * 4.4) / 0.10;
        float r2 = (dist - ripple * 4.4 + 0.35) / 0.22;
        col += float3(1.0) * (exp(-r1 * r1) + 0.5 * exp(-r2 * r2)) * (1.0 - ripple) * 0.55;
    }
    col = mix(col, float3(1.0), flash * 0.9);

    col += (hash21(position) - 0.5) * 0.012;  // a breath of grain; also hides banding
    col = clamp(col, 0.0, 1.0);
    return half4(half3(col) * color.a, color.a);
}
