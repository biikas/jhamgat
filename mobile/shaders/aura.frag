#version 460 core
// Animated avatars. Drawn on a square around the avatar; the avatar circle has radius uR px at the centre.
// uKind: 0 fire, 1 thunder, 2 frost, 3 stars, 4 lava, 5 aurora, 6 smoke, 7 petals, 8 gold.
// uFront: 0 = the effect behind the photo, 1 = the edge drawn over it.
// Output is premultiplied; rgb above alpha adds light.
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform float uR;
uniform float uKind;
uniform float uFront;

out vec4 fragColor;

const float TAU = 6.2831853;

float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float hash1(float x) { return fract(sin(x * 127.1 + 3.7) * 43758.5453); }
float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
  float v = 0.0, a = 0.5;
  for (int i = 0; i < 5; i++) { v += a * noise(p); p = p * 2.03 + vec2(17.1, 9.2); a *= 0.5; }
  return v;
}

vec4 layer(vec3 c, float a) { a = clamp(a, 0.0, 1.0); return vec4(c * a, a); }
vec4 over(vec4 top, vec4 bot) { return top + bot * (1.0 - top.a); }

vec3 blackbody(float v) {
  vec3 c = mix(vec3(0.35, 0.03, 0.0), vec3(0.9, 0.16, 0.02), smoothstep(0.0, 0.28, v));
  c = mix(c, vec3(1.0, 0.48, 0.05), smoothstep(0.22, 0.5, v));
  c = mix(c, vec3(1.0, 0.8, 0.32), smoothstep(0.48, 0.78, v));
  return mix(c, vec3(1.0, 0.97, 0.85), smoothstep(0.8, 1.0, v));
}

mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }

// Candle-like flames: short tongues rising from the upper rim, hot yellow at the base, red and see-through at the tips.
vec4 fire(vec2 p, float d, float t) {
  float h = d - 1.0;
  float up = clamp(-p.y / max(d, 0.001), -1.0, 1.0);
  float maxH = 0.03 + 0.34 * smoothstep(-0.1, 1.0, up);
  // Tongues: noise stretched upwards and scrolled up, bent by a slower noise so they sway.
  vec2 q = vec2(p.x * 4.2 + 0.6 * sin(t * 0.9 + p.y * 3.0), p.y * 2.2 + t * 2.1);
  float n = fbm(q + vec2(fbm(q * 0.7 + vec2(0.0, t * 0.6)) * 0.9, 0.0));
  float lick = pow(noise(vec2(p.x * 6.0 + sin(t) * 0.5, t * 1.6)), 1.6);
  float tongue = maxH * (0.3 + 0.9 * n + 0.8 * lick) * (0.92 + 0.08 * sin(t * 9.0 + p.x * 4.0));
  float v = clamp(1.0 - h / max(tongue, 0.001), 0.0, 1.0);
  v *= smoothstep(-0.03, 0.01, h);
  vec3 col = blackbody(0.25 + 0.75 * v);
  float a = smoothstep(0.0, 0.45, v);
  vec4 c = layer(col, a * 0.95);
  // A soft warm glow on the rim, like firelight.
  float glow = exp(-max(h, 0.0) * 14.0) * smoothstep(0.0, 1.0, up) * 0.3;
  c = over(c, layer(vec3(1.0, 0.45, 0.1), glow));
  return c * smoothstep(0.95, 1.0, d);
}

// Electric arcs crawling over the rim, with strikes that light everything up.
vec4 thunder(vec2 p, float d, float t) {
  float ang = atan(p.y, p.x);
  float k = floor(t * 1.6);
  float flash = step(0.55, hash(vec2(k, 3.1))) * exp(-fract(t * 1.6) * 5.0);
  float arcs = 0.0;
  for (int i = 0; i < 4; i++) {
    float fi = float(i);
    float jitter = floor(t * 14.0 + fi * 0.37);
    float rr = 1.07 + 0.22 * (noise(vec2(ang * 2.6 + fi * 11.0, jitter * 0.61)) - 0.5) + 0.07 * (noise(vec2(ang * 11.0, jitter * 1.3 + fi)) - 0.5);
    float seg = smoothstep(0.42, 0.58, noise(vec2(ang * 1.4 + fi * 4.0, jitter * 0.23 + fi)));
    float w = abs(d - rr);
    arcs += (exp(-w * 90.0) * 1.3 + exp(-w * 22.0) * 0.35) * seg;
  }
  arcs *= 0.8 + flash;
  float glow = exp(-max(d - 1.0, 0.0) * 6.0) * (0.45 + 0.25 * sin(t * 31.0) * sin(t * 17.0) + flash * 0.6);
  // A deep blue charge behind, so it shows on light backgrounds too.
  vec4 c = layer(vec3(0.08, 0.1, 0.42), glow * 0.65);
  c = over(layer(vec3(0.3, 0.42, 1.0), clamp(arcs, 0.0, 1.0) * 0.95), c);
  c.rgb += vec3(0.45, 0.55, 1.0) * glow * 0.35 + vec3(0.8, 0.88, 1.0) * clamp(arcs - 0.6, 0.0, 2.0) * 0.7;
  return c * smoothstep(0.92, 1.0, d);
}

// A crown of ice crystals: faceted shards of different lengths, a frosted rim, cold mist and glints.
vec4 frost(vec2 p, float d, float t) {
  float ang = atan(p.y, p.x) + 3.14159265;
  vec4 c = vec4(0.0);
  for (int ring = 0; ring < 2; ring++) {
    float fr = float(ring);
    float n = 15.0 + fr * 8.0;
    float sa = ang / TAU * n + fr * 0.5;
    float id = floor(sa);
    float w = fract(sa) - 0.5;
    float len = (0.14 + 0.34 * hash1(id * 1.7 + fr * 9.0)) * (1.0 - fr * 0.45);
    float tilt = (hash1(id * 3.1 + fr) - 0.5) * 0.5;
    float r = (d - 0.97) / max(len, 0.01);
    float wx = w - tilt * r;
    float halfw = 0.42 * (1.0 - r);
    float shard = smoothstep(halfw, halfw - 0.06, abs(wx)) * step(0.0, r) * step(r, 1.0);
    // Two facets lit differently, a bright edge and a white tip.
    float facet = wx > 0.0 ? 1.0 : 0.62;
    vec3 col = mix(vec3(0.25, 0.6, 0.85), vec3(0.85, 0.96, 1.0), r) * facet;
    col += vec3(1.0) * smoothstep(0.04, 0.0, abs(wx)) * 0.35;
    float shine = smoothstep(0.08, 0.0, abs(fract(r * 2.0 - t * 0.35 + id * 0.3) - 0.5)) * 0.3;
    c = over(layer(col + shine, shard * (0.92 - fr * 0.15)), c);
  }
  // Frosted crust right on the rim.
  float crust = smoothstep(0.08, 0.0, abs(d - 1.0)) * (0.55 + 0.45 * fbm(p * 9.0));
  c = over(layer(vec3(0.9, 0.97, 1.0), crust * 0.85), c);
  // Cold mist drifting out.
  float mist = fbm(vec2(ang * 1.6 + t * 0.3, d * 3.5 - t * 0.5));
  float halo = exp(-max(d - 1.0, 0.0) * 4.5) * mist;
  c = over(c, layer(vec3(0.55, 0.82, 1.0), halo * 0.55));
  // Glints that wink on and off.
  vec2 g = floor(p * 16.0);
  float gl = step(0.975, hash(g + floor(t * 2.5))) * smoothstep(0.35, 0.0, length(fract(p * 16.0) - 0.5)) * exp(-max(d - 1.0, 0.0) * 3.0);
  c.rgb += vec3(1.0) * gl * 1.4;
  c.a = clamp(c.a + gl * 0.6, 0.0, 1.0);
  return c * smoothstep(0.9, 1.0, d);
}

// Starlight: a few stars on tilted orbits round the photo, each with a fading trail and a soft cross glare.
vec4 cosmic(vec2 p, float d, float t) {
  float halo = exp(-pow((d - 1.03) * 9.0, 2.0));
  vec4 c = layer(vec3(0.45, 0.5, 1.0), halo * 0.18);
  for (int i = 0; i < 4; i++) {
    float fi = float(i);
    float tilt = 0.82 + 0.18 * hash1(fi + 0.3);
    float plane = hash1(fi * 3.7) * TAU;
    float R = 1.2 + 0.12 * hash1(fi * 5.1);
    float dir = mod(fi, 2.0) < 1.0 ? 1.0 : -1.0;
    float sp = (0.45 + 0.35 * hash1(fi * 7.3)) * dir;
    float a = t * sp + fi * 1.9;
    vec3 tint = mix(vec3(0.6, 0.72, 1.0), vec3(1.0, 0.84, 0.55), step(2.5, fi));
    float trail = 0.0;
    for (int j = 1; j < 14; j++) {
      float fj = float(j);
      float aj = a - sp * fj * 0.09;
      vec2 e = rot(plane) * vec2(cos(aj) * R, sin(aj) * R * tilt);
      trail += exp(-dot(p - e, p - e) * 500.0) * (1.0 - fj / 14.0);
    }
    vec2 s = rot(plane) * vec2(cos(a) * R, sin(a) * R * tilt);
    vec2 v = p - s;
    float tw = 0.75 + 0.25 * sin(t * 7.0 + fi * 2.0);
    float core = exp(-dot(v, v) * 700.0);
    float glow = exp(-length(v) * 11.0) * 0.6;
    float spikes = (exp(-abs(v.x) * 70.0) * exp(-abs(v.y) * 7.0) + exp(-abs(v.y) * 70.0) * exp(-abs(v.x) * 7.0)) * 0.8;
    float l = (core * 1.8 + glow + spikes) * tw + trail * 0.45;
    // Half of each orbit passes behind the photo.
    c = over(layer(tint, clamp(l, 0.0, 1.0)), c);
    c.rgb += tint * core * 0.6;
  }
  // Faint stardust that twinkles.
  vec2 g = floor(p * 22.0);
  float dust = step(0.965, hash(g)) * (0.5 + 0.5 * sin(t * 3.0 + hash(g + 2.0) * 40.0));
  dust *= smoothstep(0.25, 0.0, length(fract(p * 22.0) - 0.5)) * exp(-max(d - 1.0, 0.0) * 5.0);
  c = over(layer(vec3(0.85, 0.9, 1.0), dust * 0.8), c);
  return c * smoothstep(0.95, 1.0, d);
}

// Cells for the lava crust: distance to the nearest seam between plates.
float seams(vec2 x) {
  vec2 n = floor(x), f = fract(x);
  float f1 = 8.0, f2 = 8.0;
  for (int j = -1; j <= 1; j++)
    for (int i = -1; i <= 1; i++) {
      vec2 g = vec2(float(i), float(j));
      vec2 o = vec2(hash(n + g), hash(n + g + 19.3));
      float dd = length(g + o - f);
      if (dd < f1) { f2 = f1; f1 = dd; } else if (dd < f2) { f2 = dd; }
    }
  return f2 - f1;
}

// A molten rim: dark cooled plates with glowing seams that breathe, heat haze outside and a few rising embers.
vec4 lava(vec2 p, float d, float t) {
  float ang = atan(p.y, p.x);
  float band = smoothstep(1.15, 1.09, d);
  vec2 q = vec2(ang * 3.2 + t * 0.06, d * 7.0);
  float e = seams(q);
  float n = fbm(q * 0.8 + vec2(t * 0.05, 0.0));
  float pulse = 0.7 + 0.3 * sin(t * 1.3 + n * 7.0);
  float heat = clamp(smoothstep(0.16, 0.0, e) * pulse + smoothstep(0.62, 0.85, n) * 0.35, 0.0, 1.0);
  vec3 crust = vec3(0.07, 0.035, 0.03) + vec3(0.12, 0.05, 0.03) * n;
  vec3 col = mix(crust, blackbody(0.35 + 0.65 * heat), heat);
  vec4 c = layer(col, band);
  c.rgb += blackbody(0.8) * heat * band * 0.25;
  // Heat glow outside the rim.
  float glow = exp(-max(d - 1.12, 0.0) * 9.0) * (1.0 - band) * (0.75 + 0.25 * sin(t * 1.3));
  c = over(c, layer(vec3(1.0, 0.33, 0.05), glow * 0.42));
  // Embers rising off the top.
  for (int i = 0; i < 7; i++) {
    float fi = float(i);
    float ph = fract(t * (0.22 + 0.12 * hash1(fi * 2.3)) + hash1(fi * 9.1));
    float a0 = -1.5708 + (hash1(fi * 4.7) - 0.5) * 2.4;
    vec2 base = vec2(cos(a0), sin(a0)) * 1.12;
    vec2 pos = base + vec2(0.06 * sin(t * 2.0 + fi * 3.0), -ph * 0.42);
    float em = exp(-dot(p - pos, p - pos) * 3200.0) * (1.0 - ph) * (0.6 + 0.4 * sin(t * 13.0 + fi));
    c = over(layer(blackbody(0.85), em * 1.2), c);
  }
  return c * smoothstep(0.95, 1.0, d);
}

// Northern lights: curtains of green, teal and violet light rising from the upper rim, rippling slowly.
vec4 aurora(vec2 p, float d, float t) {
  float h = d - 1.0;
  float ang = atan(p.y, p.x);
  float up = clamp(-p.y / max(d, 0.001), -1.0, 1.0);
  float fold = noise(vec2(ang * 3.0 + t * 0.18, t * 0.07));
  float x = ang * 9.0 + fold * 5.0;
  float streak = 0.35 + 0.65 * pow(noise(vec2(x * 3.0, t * 0.25)), 1.5);
  float height = (0.22 + 0.4 * noise(vec2(ang * 2.0 - t * 0.12, 3.0))) * smoothstep(-0.9, 0.6, up);
  float v = exp(-max(h, 0.0) / max(height, 0.01) * 1.6) * smoothstep(-0.02, 0.02, h) * streak * 1.25;
  float k = clamp(h / max(height, 0.01), 0.0, 1.0);
  vec3 col = mix(vec3(0.15, 0.95, 0.55), vec3(0.1, 0.75, 0.9), smoothstep(0.1, 0.5, k));
  col = mix(col, vec3(0.65, 0.35, 1.0), smoothstep(0.45, 1.0, k));
  vec4 c = layer(col, v * 0.9);
  c.rgb += col * v * 0.5;
  return c * smoothstep(0.95, 1.0, d);
}

// Incense smoke: soft grey wisps that curl up off the rim and thin out as they rise.
vec4 smoke(vec2 p, float d, float t) {
  float h = d - 1.0;
  float up = clamp(-p.y / max(d, 0.001), -1.0, 1.0);
  vec2 q = vec2(p.x * 1.7, p.y * 1.2 + t * 0.28);
  vec2 w = vec2(fbm(q + vec2(t * 0.08, 0.0)), fbm(q + vec2(5.2, 1.3) - vec2(0.0, t * 0.05)));
  float n = fbm(q * 1.1 + w * 2.6);
  float ribbons = smoothstep(0.45, 0.75, n);
  float dens = ribbons * exp(-max(h, 0.0) * 2.0) * smoothstep(-0.02, 0.06, h) * (0.35 + 0.65 * smoothstep(-0.6, 1.0, up));
  vec3 col = mix(vec3(0.3, 0.31, 0.36), vec3(0.8, 0.81, 0.85), n);
  return layer(col, dens * 0.85) * smoothstep(0.95, 1.0, d);
}

// Petals drifting down past the photo, tumbling as they fall, with a soft pink glow.
vec4 sakura(vec2 p, float d, float t) {
  vec4 c = layer(vec3(1.0, 0.72, 0.82), exp(-max(d - 1.0, 0.0) * 8.0) * 0.3 * smoothstep(0.95, 1.0, d));
  for (int i = 0; i < 10; i++) {
    float fi = float(i);
    float side = hash1(fi * 1.3) < 0.5 ? -1.0 : 1.0;
    float ph = fract(t * (0.09 + 0.05 * hash1(fi * 2.9)) + hash1(fi * 6.1));
    float x0 = side * (0.75 + 0.55 * hash1(fi * 3.3));
    vec2 pos = vec2(x0 + 0.14 * sin(t * (0.9 + hash1(fi)) + fi * 2.0), -1.5 + ph * 3.0);
    vec2 v = rot(t * (0.8 + hash1(fi * 8.0)) * side + fi) * (p - pos);
    v.x /= max(abs(cos(t * 1.7 + fi * 1.3)), 0.25); // tumbling
    float sz = 0.13 + 0.05 * hash1(fi * 5.5);
    float shape = length(v / vec2(sz, sz * 0.62));
    float notch = smoothstep(0.03, 0.0, length(v - vec2(sz * 0.95, 0.0)) - sz * 0.18);
    float petal = smoothstep(1.0, 0.85, shape) * (1.0 - notch);
    vec3 col = mix(vec3(1.0, 0.86, 0.9), vec3(0.95, 0.52, 0.66), smoothstep(0.2, 1.0, shape));
    float fade = smoothstep(0.0, 0.1, ph) * smoothstep(1.0, 0.85, ph);
    c = over(layer(col, petal * fade * 0.95), c);
  }
  return c;
}

// Gold: a polished rim with a slow sheen, and glittering dust that rises and twinkles.
vec4 gold(vec2 p, float d, float t) {
  float ang = atan(p.y, p.x);
  float band = smoothstep(1.11, 1.08, d) * smoothstep(0.96, 0.99, d);
  float sheen = pow(max(0.0, cos(ang - t * 0.9)), 18.0) + 0.5 * pow(max(0.0, cos(ang - t * 0.9 + 3.1)), 30.0);
  float bevel = 1.0 - abs((d - 1.04) / 0.07);
  vec3 metal = mix(vec3(0.55, 0.36, 0.08), vec3(1.0, 0.82, 0.42), clamp(bevel * 0.8 + 0.2 * sin(ang * 3.0), 0.0, 1.0));
  vec4 c = layer(metal + vec3(1.0, 0.95, 0.8) * sheen * 0.9, band);
  float glow = exp(-max(d - 1.1, 0.0) * 8.0) * 0.35 * smoothstep(0.98, 1.1, d);
  c = over(c, layer(vec3(1.0, 0.78, 0.3), glow));
  for (int i = 0; i < 12; i++) {
    float fi = float(i);
    float ph = fract(t * (0.12 + 0.08 * hash1(fi * 3.1)) + hash1(fi * 7.7));
    float a0 = hash1(fi * 2.2) * TAU;
    vec2 pos = vec2(cos(a0), sin(a0)) * (1.1 + 0.15 * hash1(fi * 4.4)) + vec2(0.05 * sin(t + fi), -ph * 0.5);
    float tw = pow(0.5 + 0.5 * sin(t * 6.0 + fi * 5.0), 3.0);
    vec2 v = p - pos;
    float sp = exp(-dot(v, v) * 1200.0) + (exp(-abs(v.x) * 90.0) * exp(-abs(v.y) * 11.0) + exp(-abs(v.y) * 90.0) * exp(-abs(v.x) * 11.0)) * 0.7 * tw;
    c = over(layer(vec3(1.0, 0.86, 0.5), clamp(sp * (1.0 - ph) * (0.5 + tw), 0.0, 1.0)), c);
  }
  return c * smoothstep(0.95, 1.0, d);
}

void main() {
  vec2 fc = FlutterFragCoord().xy;
  vec2 p = (fc - uSize * 0.5) / uR;
  float d = length(p);
  vec4 c;
  if (uKind < 0.5) c = fire(p, d, uTime);
  else if (uKind < 1.5) c = thunder(p, d, uTime);
  else if (uKind < 2.5) c = frost(p, d, uTime);
  else if (uKind < 3.5) c = cosmic(p, d, uTime);
  else if (uKind < 4.5) c = lava(p, d, uTime);
  else if (uKind < 5.5) c = aurora(p, d, uTime);
  else if (uKind < 6.5) c = smoke(p, d, uTime);
  else if (uKind < 7.5) c = sakura(p, d, uTime);
  else c = gold(p, d, uTime);
  // Over the photo, only a thin rim, so the face stays clear; behind, fade out before the square's edge.
  float edge = uSize.x * 0.5 / uR;
  if (uFront > 0.5) c *= smoothstep(0.86, 0.97, d) * (1.0 - smoothstep(1.0, 1.06, d)) * 0.9;
  else c *= smoothstep(0.97, 1.0, d) * (1.0 - smoothstep(edge * 0.8, edge * 0.98, d));
  fragColor = c;
}
