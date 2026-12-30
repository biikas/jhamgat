#version 460 core
// Moving chat backgrounds, painted on the GPU: real light, haze, depth of field and slow natural motion.
// uKind: 0 himal, 1 diyo, 2 stars, 3 aurora, 4 monsoon, 5 gurans, 6 holi, 7 snow, 8 lake, 9 flags, 10 kites, 11 fireflies.
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform float uKind;

out vec4 fragColor;

const float PI = 3.14159265;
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
float fbm3(vec2 p) {
  float v = 0.0, a = 0.5;
  for (int i = 0; i < 3; i++) { v += a * noise(p); p = p * 2.03 + vec2(5.1, 1.3); a *= 0.5; }
  return v;
}
// Sharp-crested noise for mountain ridges.
float ridged(vec2 p) {
  float v = 0.0, a = 0.55;
  for (int i = 0; i < 6; i++) {
    float n = 1.0 - abs(noise(p) * 2.0 - 1.0);
    v += a * n * n;
    p = p * 2.07 + vec2(3.1, 7.7);
    a *= 0.48;
  }
  return v;
}
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec3 over(vec3 bg, vec3 c, float a) { return mix(bg, c, clamp(a, 0.0, 1.0)); }

// ---------------------------------------------------------------- shared pieces

// A mountain range: the ridge's height (screen y, 0 top) at x.
float rangeY(float x, float base, float amp, float freq, float seed) {
  return base - amp * ridged(vec2(x * freq + seed, seed * 1.7));
}

// The broad shape of a range (fewer octaves): used for lighting, so faces are smooth and not streaky.
float rangeSoft(float x, float base, float amp, float freq, float seed) {
  vec2 q = vec2(x * freq + seed, seed * 1.7);
  float v = 0.0, a = 0.55;
  for (int i = 0; i < 3; i++) {
    float n = 1.0 - abs(noise(q) * 2.0 - 1.0);
    v += a * n * n;
    q = q * 2.07 + vec2(3.1, 7.7);
    a *= 0.48;
  }
  return base - amp * v;
}

// Paints a lit mountain range over col. sunDir > 0: sun on the right. snowLine: how far down the snow reaches.
vec3 mountains(vec3 col, vec2 uv, float base, float amp, float freq, float seed, vec3 rock, vec3 lit, vec3 snow, float snowLine,
               vec3 haze, float hazeAmt, float sunDir) {
  float y = rangeY(uv.x, base, amp, freq, seed);
  if (uv.y < y) return col;
  float depth = uv.y - y;
  float e = 0.012;
  float slope = (rangeSoft(uv.x + e, base, amp, freq, seed) - rangeSoft(uv.x - e, base, amp, freq, seed)) / (2.0 * e);
  // The rock face as a little height field: its slope across decides light or shade, so ribs and gullies show up.
  vec2 q = vec2(uv.x * freq * 3.6, uv.y * freq * 4.6) + seed;
  float g = 0.004 * freq * 3.6;
  float gx = (fbm(q + vec2(g, 0.0)) - fbm(q - vec2(g, 0.0))) / (2.0 * g);
  float near = exp(-depth * 18.0);
  float face = clamp(0.5 - gx * sunDir * 0.45 - slope * sunDir * 0.5 * near, 0.0, 1.0);
  face = smoothstep(0.15, 0.85, face);
  float high = 1.0 - smoothstep(base - amp * 0.95, base - amp * 0.25, y);
  // Snow clings to the upper slopes and lies in the gullies, thinning out lower down.
  float tex = fbm(q * 0.8);
  float snowy = smoothstep(0.0, 0.12, high * 0.9 + tex * 0.45 - depth / max(snowLine, 0.001) * 0.5 - 0.25) * step(0.001, snowLine);
  vec3 c = mix(rock, lit, face);
  c = mix(c, mix(snow * 0.7, snow, face), clamp(snowy, 0.0, 1.0));
  // Air between us and the range: thicker lower down.
  c = mix(c, haze, clamp(hazeAmt + smoothstep(0.0, 0.25, depth) * 0.35 * hazeAmt, 0.0, 1.0));
  return mix(col, c, smoothstep(0.0, 0.0015, depth));
}

// Soft, drifting clouds: density in 0..1.
float clouds(vec2 p, float t, float cover) {
  float n = fbm(p + vec2(t * 0.012, 0.0));
  n += 0.5 * fbm(p * 2.3 - vec2(t * 0.02, 0.0)) - 0.25;
  return smoothstep(1.0 - cover, 1.0 - cover + 0.35, n);
}

// Out-of-focus lights: big soft discs with a brighter rim, like a camera lens sees them.
vec3 bokeh(vec2 p, float t, float cell, float seed, vec3 a, vec3 b, float amount) {
  vec2 q = p / cell + vec2(t * 0.01, t * 0.004) * (1.0 + seed);
  vec2 id = floor(q);
  vec3 acc = vec3(0.0);
  for (int j = -1; j <= 1; j++)
    for (int i = -1; i <= 1; i++) {
      vec2 g = id + vec2(float(i), float(j));
      float h = hash(g + seed);
      if (h > amount) continue;
      vec2 o = vec2(hash(g + 3.1 + seed), hash(g + 7.7 + seed));
      float r = 0.25 + 0.3 * hash(g + 1.3 + seed);
      float d = length(q - g - o);
      float disc = smoothstep(r, r - 0.05, d);
      float rim = smoothstep(r - 0.09, r - 0.02, d) * disc;
      float tw = 0.75 + 0.25 * sin(t * (0.3 + h) + h * 30.0);
      acc += mix(a, b, hash(g + 5.5 + seed)) * (disc * 0.55 + rim * 0.25) * tw;
    }
  return acc;
}

// Stars at three brightness levels, twinkling.
vec3 starfield(vec2 p, float t, float density) {
  vec3 s = vec3(0.0);
  for (int k = 0; k < 3; k++) {
    float fk = float(k);
    float sc = 90.0 + fk * 70.0;
    vec2 q = p * sc;
    vec2 id = floor(q);
    float h = hash(id + fk * 13.0);
    if (h < 1.0 - density * (0.6 + fk * 0.5)) continue;
    vec2 o = vec2(hash(id + 2.0), hash(id + 5.0)) * 0.7 + 0.15;
    float d = length(fract(q) - o);
    float b = (1.0 - fk * 0.3) * (0.55 + 0.45 * sin(t * (1.5 + h * 3.0) + h * 40.0));
    vec3 tint = mix(vec3(0.75, 0.82, 1.0), vec3(1.0, 0.88, 0.72), hash(id + 9.0));
    s += tint * exp(-d * d * 220.0) * b;
  }
  return s;
}

// A forest edge: pines of random heights along a line (screen y of the tops at x).
float pinesY(float x, float base, float amp, float freq, float seed) {
  float best = 0.0;
  // Two staggered rows of trees with random spacing, heights and widths; tiers of branches make the edge ragged.
  for (int k = 0; k < 2; k++) {
    float u = x * freq * (1.0 + 0.37 * float(k)) + float(k) * 0.5;
    float id = floor(u);
    float f = fract(u) - (hash1(id + seed + float(k) * 3.0) - 0.5) * 0.4;
    float h = 0.45 + 0.55 * hash1(id * 1.3 + seed + float(k));
    float w = 0.45 + 0.3 * hash1(id * 2.1 + seed);
    float cone = max(0.0, 1.0 - abs(f - 0.5) / w);
    float tiers = 1.0 - 0.18 * fract(cone * 5.0 + hash1(id));
    best = max(best, pow(cone, 1.3) * tiers * h * (1.0 - 0.25 * float(k)));
  }
  float hill = 0.35 * fbm3(vec2(x * 3.0, seed));
  return base - amp * (best + hill);
}

// ---------------------------------------------------------------- 0 Himalayan dawn

vec3 himal(vec2 uv, vec2 p, float t) {
  vec2 sun = vec2(0.74, 0.4);
  vec3 col = mix(vec3(0.42, 0.55, 0.86), vec3(0.98, 0.84, 0.74), smoothstep(0.0, 0.55, uv.y));
  col = mix(col, vec3(1.0, 0.78, 0.62), smoothstep(0.35, 0.6, uv.y) * 0.5);
  float sd = length((uv - sun) * vec2(1.0, 1.4));
  col += vec3(1.0, 0.75, 0.5) * exp(-sd * 9.0) * 0.55 + vec3(1.0, 0.95, 0.85) * smoothstep(0.035, 0.03, sd);
  // High thin cloud catching the light.
  float c = clouds(vec2(p.x * 2.2, uv.y * 7.0), t, 0.42) * smoothstep(0.45, 0.1, uv.y);
  col = over(col, mix(vec3(0.9, 0.82, 0.92), vec3(1.0, 0.86, 0.74), smoothstep(0.1, 0.4, uv.y)), c * 0.6);
  vec3 haze1 = vec3(0.92, 0.8, 0.8);
  col = mountains(col, uv, 0.6, 0.3, 2.4, 3.0, vec3(0.36, 0.38, 0.56), vec3(0.92, 0.72, 0.66), vec3(1.0, 0.94, 0.9), 0.16, haze1, 0.12, 1.0);
  // Valley mist.
  float mist = fbm(vec2(p.x * 3.0 + t * 0.02, uv.y * 12.0)) * smoothstep(0.52, 0.64, uv.y) * smoothstep(0.8, 0.66, uv.y);
  col = over(col, vec3(0.96, 0.88, 0.88), mist * 0.75);
  col = mountains(col, uv, 0.74, 0.1, 5.0, 11.0, vec3(0.42, 0.44, 0.62), vec3(0.62, 0.58, 0.72), vec3(0.62, 0.58, 0.72), 0.0, haze1, 0.3, 1.0);
  col = mountains(col, uv, 0.86, 0.09, 7.0, 21.0, vec3(0.27, 0.3, 0.44), vec3(0.38, 0.38, 0.52), vec3(0.38, 0.38, 0.52), 0.0, haze1, 0.12, 1.0);
  return col;
}

// ---------------------------------------------------------------- 1 Diyo night (Tihar)

vec3 diyo(vec2 uv, vec2 p, float t) {
  vec3 col = mix(vec3(0.07, 0.03, 0.1), vec3(0.22, 0.06, 0.09), uv.y);
  col += bokeh(p, t, 0.16, 1.0, vec3(1.0, 0.62, 0.22), vec3(1.0, 0.4, 0.35), 0.35) * 0.55;
  col += bokeh(p * 1.6 + 3.0, t, 0.12, 2.0, vec3(1.0, 0.8, 0.4), vec3(0.95, 0.45, 0.6), 0.3) * 0.3;
  // A ledge with diyos along the bottom.
  float ledge = 0.9;
  if (uv.y > ledge) col = mix(vec3(0.16, 0.06, 0.05), vec3(0.08, 0.03, 0.03), (uv.y - ledge) / (1.0 - ledge));
  float aspect = uSize.x / uSize.y;
  for (int i = 0; i < 5; i++) {
    float fi = float(i);
    vec2 base = vec2((0.1 + fi * 0.2) * aspect, ledge);
    vec2 q = (p - base) / 0.06;
    // Clay bowl.
    float bowl = step(q.y, 0.0) * step(-0.45, q.y) * step(length(q * vec2(1.0, 2.2)), 1.0);
    vec3 clay = mix(vec3(0.45, 0.18, 0.08), vec3(0.75, 0.35, 0.15), smoothstep(-0.45, 0.0, q.y) * (0.6 + 0.4 * q.x));
    col = mix(col, clay, bowl);
    // Flame: a flickering teardrop above the wick, white-yellow core, orange edge.
    float fl = t * 9.0 + fi * 3.0;
    vec2 fq = q - vec2(0.03 * sin(fl * 0.7) + 0.02 * noise(vec2(fl, fi)), 0.05);
    float k = clamp(fq.y / (0.75 + 0.1 * sin(fl)), 0.0, 1.0);
    float w = 0.22 * pow(1.0 - k, 0.9) * sqrt(k + 0.06);
    float flame = smoothstep(w + 0.03, w - 0.02, abs(fq.x)) * step(0.0, fq.y) * step(fq.y, 0.85);
    vec3 fc = mix(vec3(1.0, 0.97, 0.85), vec3(1.0, 0.55, 0.12), smoothstep(0.0, 0.18, abs(fq.x) / max(w, 0.01) * 0.2 + k * 0.6));
    col = mix(col, fc, flame);
    // Its warm light.
    col += vec3(1.0, 0.55, 0.18) * exp(-length(q - vec2(0.0, 0.35)) * 1.6) * 0.32 * (0.9 + 0.1 * sin(fl * 1.3));
  }
  return col;
}

// ---------------------------------------------------------------- 2 Stars (with the Milky Way)

vec3 stars(vec2 uv, vec2 p, float t) {
  vec3 col = mix(vec3(0.01, 0.015, 0.04), vec3(0.05, 0.05, 0.12), uv.y);
  // The Milky Way: a diagonal band with dark dust lanes.
  vec2 r = rot(0.6) * (uv - vec2(0.5, 0.45));
  float band = exp(-r.y * r.y * 28.0);
  float dust = smoothstep(0.45, 0.7, fbm(r * vec2(4.0, 12.0) + 2.0));
  float glow = fbm(r * vec2(3.0, 9.0) + vec2(t * 0.002, 0.0));
  col += mix(vec3(0.25, 0.2, 0.35), vec3(0.45, 0.4, 0.5), glow) * band * glow * (1.0 - dust * 0.75) * 0.75;
  col += starfield(p + vec2(t * 0.0015, 0.0), t, 0.18 + band * 0.5);
  // A shooting star every few seconds.
  float k = floor(t / 7.0);
  float ph = fract(t / 7.0) * 7.0;
  if (ph < 0.9) {
    vec2 a = vec2(hash1(k) * 0.8 + 0.1, hash1(k + 3.0) * 0.3 + 0.05);
    vec2 dir = normalize(vec2(-0.6 + hash1(k + 5.0) * 0.2, 0.35));
    vec2 head = a + dir * ph * 0.5;
    vec2 v = uv - head;
    float along = dot(v, -dir);
    float across = length(v + dir * along);
    float tail = step(0.0, along) * exp(-along * 18.0) * exp(-across * across * 60000.0);
    col += vec3(0.9, 0.95, 1.0) * tail * (1.0 - ph / 0.9) * 1.4;
  }
  // Ridge line at the bottom with a faint skyglow.
  col += vec3(0.08, 0.07, 0.12) * smoothstep(0.6, 0.9, uv.y);
  float ry = rangeY(uv.x, 0.93, 0.12, 3.0, 5.0);
  col = mix(col, vec3(0.01, 0.012, 0.02), smoothstep(ry, ry + 0.002, uv.y));
  return col;
}

// ---------------------------------------------------------------- 3 Aurora

vec3 aurora(vec2 uv, vec2 p, float t) {
  vec3 col = mix(vec3(0.005, 0.02, 0.04), vec3(0.03, 0.06, 0.1), uv.y);
  col += starfield(p, t, 0.12) * 0.8;
  // Curtains: a folded band whose rays reach up; the bottom edge is sharp and green, the tops fade to violet.
  for (int i = 0; i < 2; i++) {
    float fi = float(i);
    float base = 0.42 + fi * 0.08 + 0.07 * sin(uv.x * 3.0 + t * 0.06 + fi * 2.0) + 0.05 * (fbm3(vec2(uv.x * 2.0 + t * 0.03, fi)) - 0.5);
    float fold = fbm3(vec2(uv.x * 3.0 + t * 0.04, fi * 5.0));
    float rays = pow(noise(vec2(uv.x * 60.0 + fold * 18.0, t * 0.15 + fi)), 2.0) * 0.8 + 0.35;
    float above = base - uv.y;
    float v = smoothstep(-0.01, 0.01, above) * exp(-max(above, 0.0) * (5.0 + fi * 2.0)) * rays;
    float shimmer = 0.75 + 0.25 * sin(uv.x * 40.0 + t * 0.8 + fold * 10.0);
    vec3 c = mix(vec3(0.15, 1.0, 0.55), vec3(0.1, 0.8, 0.7), smoothstep(0.0, 0.08, above));
    c = mix(c, vec3(0.6, 0.3, 0.95), smoothstep(0.08, 0.3, above));
    col += c * v * shimmer * (0.55 - fi * 0.2);
  }
  // Mountains and a still lake reflecting the sky.
  float ry = rangeY(uv.x, 0.78, 0.14, 2.6, 9.0);
  float lake = 0.84;
  if (uv.y > lake) {
    vec2 m = vec2(uv.x + 0.004 * sin(uv.y * 220.0 + t * 1.2), 2.0 * lake - uv.y);
    float rry = rangeY(m.x, 0.78, 0.14, 2.6, 9.0);
    vec3 sky = col * 0.0;
    float base = 0.42 + 0.07 * sin(m.x * 3.0 + t * 0.06);
    sky = vec3(0.03, 0.06, 0.1) + vec3(0.15, 0.9, 0.5) * exp(-max(base - m.y, 0.0) * 5.0) * smoothstep(-0.01, 0.01, base - m.y) * 0.25;
    sky = mix(sky, vec3(0.01, 0.015, 0.02), smoothstep(rry, rry + 0.003, m.y));
    col = sky * 0.7;
  } else {
    col = mix(col, vec3(0.01, 0.015, 0.025), smoothstep(ry, ry + 0.002, uv.y));
  }
  return col;
}

// ---------------------------------------------------------------- 4 Monsoon window

vec3 cityBlur(vec2 uv, vec2 p, float t) {
  vec3 col = mix(vec3(0.24, 0.29, 0.38), vec3(0.42, 0.48, 0.56), uv.y);
  col += bokeh(p, t * 0.5, 0.14, 4.0, vec3(1.0, 0.75, 0.4), vec3(0.6, 0.75, 1.0), 0.28) * 0.35 * smoothstep(0.2, 0.7, uv.y);
  col += vec3(0.1, 0.1, 0.12) * fbm3(p * 3.0);
  return col;
}

vec3 monsoon(vec2 uv, vec2 p, float t) {
  vec3 col = cityBlur(uv, p, t);
  // Rain falling outside, out of focus.
  vec2 rq = vec2(p.x * 90.0 + uv.y * 8.0, uv.y * 3.0 + t * 1.6);
  float streak = smoothstep(0.82, 1.0, noise(vec2(rq.x, floor(rq.y * 6.0)))) * smoothstep(0.0, 1.0, fract(rq.y * 6.0));
  col += vec3(0.6, 0.65, 0.72) * streak * 0.08;
  // Drops on the glass: each a little lens showing the view upside down, with a dark lower rim and a glint.
  float aspect = uSize.x / uSize.y;
  for (int k = 0; k < 2; k++) {
    float fk = float(k);
    float cs = 0.05 + fk * 0.045;
    vec2 q = p / cs;
    vec2 id = floor(q);
    float h = hash(id + fk * 7.0);
    if (h < 0.62) continue;
    vec2 o = vec2(hash(id + 1.0), hash(id + 2.0)) * 0.5 + 0.25;
    // Some drops slide down now and then.
    float slide = step(0.85, hash(id + 9.0)) * fract(t * 0.05 + h) * 6.0;
    vec2 c = id + o + vec2(0.0, slide);
    vec2 d = (q - c) * vec2(1.0, 0.9);
    float r = 0.1 + 0.16 * hash(id + 3.0);
    float l = length(d);
    if (l < r) {
      vec2 look = (c * cs) - d * cs * 2.5 / r * 0.12;
      vec3 seen = cityBlur(vec2(look.x / aspect, look.y), look, t) * 1.12;
      float rim = smoothstep(r * 0.55, r, l);
      seen = mix(seen, vec3(0.08, 0.1, 0.13), rim * smoothstep(-r, r * 0.4, d.y) * 0.65);
      seen += vec3(1.0) * smoothstep(r * 0.22, 0.0, length(d + vec2(r * 0.35, r * 0.38))) * 0.8;
      col = mix(col, seen, smoothstep(r, r * 0.9, l));
    }
    // The wet trail behind a sliding drop.
    col += vec3(0.05, 0.06, 0.07) * step(0.85, hash(id + 9.0)) * smoothstep(0.08, 0.0, abs(q.x - c.x)) * step(id.y + o.y, q.y) * step(q.y, c.y);
  }
  return col;
}

// ---------------------------------------------------------------- 5 Lali gurans

vec3 gurans(vec2 uv, vec2 p, float t) {
  vec3 col = mix(vec3(0.99, 0.95, 0.93), vec3(0.96, 0.92, 0.88), uv.y);
  // A blooming forest far behind, out of focus.
  col = mix(col, vec3(0.93, 0.62, 0.62), bokeh(p, t, 0.2, 7.0, vec3(1.0), vec3(1.0), 0.3).r * 0.35);
  col = mix(col, vec3(0.62, 0.75, 0.6), bokeh(p + 9.0, t, 0.17, 8.0, vec3(1.0), vec3(1.0), 0.2).r * 0.25);
  // Petals falling at three depths: near ones big and soft.
  for (int i = 0; i < 18; i++) {
    float fi = float(i);
    float depth = hash1(fi * 3.3);
    float ph = fract(t * (0.025 + 0.03 * depth) + hash1(fi * 1.7));
    vec2 pos = vec2(hash1(fi * 5.1) + 0.06 * sin(t * (0.4 + depth) + fi), -0.1 + ph * 1.2);
    pos.x *= uSize.x / uSize.y;
    vec2 v = rot(t * (0.6 + depth) + fi) * (p - pos);
    v.x /= max(abs(cos(t * (0.8 + depth) + fi * 1.9)), 0.2);
    float sz = mix(0.012, 0.03, depth);
    float shape = length(v / vec2(sz, sz * 0.6));
    float blur = mix(0.15, 0.6, depth * depth);
    float petal = smoothstep(1.0, 1.0 - blur, shape) * (1.0 - smoothstep(0.03, 0.0, length(v - vec2(sz, 0.0)) - sz * 0.2));
    vec3 pc = mix(vec3(0.86, 0.12, 0.2), vec3(0.97, 0.45, 0.5), smoothstep(0.0, 1.0, shape) * 0.6);
    col = mix(col, pc, petal * mix(0.6, 0.9, depth));
  }
  return col;
}

// ---------------------------------------------------------------- 6 Holi colours

vec3 holiTint(float i) {
  float k = mod(i, 5.0);
  if (k < 1.0) return vec3(0.98, 0.35, 0.62);
  if (k < 2.0) return vec3(1.0, 0.78, 0.2);
  if (k < 3.0) return vec3(0.25, 0.75, 0.95);
  if (k < 4.0) return vec3(0.4, 0.85, 0.45);
  return vec3(0.6, 0.4, 0.95);
}

vec3 holi(vec2 uv, vec2 p, float t) {
  vec3 col = vec3(0.99, 0.97, 0.96);
  for (int i = 0; i < 5; i++) {
    float fi = float(i);
    vec2 c = vec2(hash1(fi * 2.1), hash1(fi * 4.7)) * vec2(uSize.x / uSize.y, 1.0);
    c += vec2(sin(t * 0.05 + fi), cos(t * 0.04 + fi * 2.0)) * 0.08;
    vec2 q = (p - c) * 2.4;
    float n = fbm(q * 1.4 + vec2(t * 0.03, -t * 0.02) + fi * 5.0);
    float puff = smoothstep(0.95, 0.15, length(q) + (n - 0.5) * 1.1);
    // Powder is darker where it's dense, lighter at the wisps.
    vec3 tint = holiTint(fi);
    vec3 pc = mix(tint, tint * 0.82, smoothstep(0.3, 1.0, puff));
    col = mix(col, pc, puff * 0.55);
  }
  // Fine powder hanging in the air.
  vec2 g = floor(p * 160.0);
  float dust = step(0.985, hash(g + floor(t * 0.5))) * 0.5;
  col = mix(col, holiTint(g.x + g.y), dust);
  return col;
}

// ---------------------------------------------------------------- 7 Snow (jaado)

vec3 snowScene(vec2 uv, vec2 p, float t) {
  vec3 col = mix(vec3(0.78, 0.84, 0.92), vec3(0.95, 0.96, 0.98), smoothstep(0.0, 0.7, uv.y));
  // Snowy pine forests fading into the fog.
  for (int i = 0; i < 3; i++) {
    float fi = float(i);
    float y = pinesY(uv.x, 0.68 + fi * 0.1, 0.12 - fi * 0.02, 14.0 - fi * 3.0, fi * 9.0);
    if (uv.y > y) {
      float dep = uv.y - y;
      vec3 tree = mix(vec3(0.17, 0.26, 0.27), vec3(0.92, 0.95, 0.98), smoothstep(0.5, 0.8, fbm3(p * vec2(160.0, 90.0))) * 0.85);
      tree = mix(tree, vec3(0.86, 0.9, 0.95), 0.75 - fi * 0.28);
      col = tree;
    }
  }
  col = mix(col, vec3(0.97, 0.98, 1.0), smoothstep(0.9, 0.96, uv.y));
  // Flakes at three depths.
  for (int k = 0; k < 3; k++) {
    float fk = float(k);
    float cs = 0.035 + fk * 0.035;
    vec2 q = p / cs + vec2(sin(t * 0.4 + p.y * 6.0 + fk) * 0.3, -t * (0.35 + fk * 0.4));
    vec2 id = floor(q);
    if (hash(id + fk * 11.0) < 0.55) continue;
    vec2 o = vec2(hash(id + 1.0), hash(id + 2.0)) * 0.6 + 0.2;
    float d = length(fract(q) - o);
    float r = 0.06 + fk * 0.05;
    float soft = 0.02 + fk * fk * 0.04;
    col = mix(col, vec3(1.0), smoothstep(r + soft, r - soft * 0.3, d) * (0.85 - fk * 0.1));
  }
  return col;
}

// ---------------------------------------------------------------- 8 Phewa sunset (lake)

vec3 lakeSky(vec2 uv, float t) {
  vec3 col = mix(vec3(0.16, 0.16, 0.38), vec3(0.95, 0.45, 0.4), smoothstep(0.05, 0.42, uv.y));
  col = mix(col, vec3(1.0, 0.72, 0.4), smoothstep(0.35, 0.52, uv.y));
  vec2 sun = vec2(0.42, 0.5);
  float sd = length((uv - sun) * vec2(1.0, 1.3));
  col += vec3(1.0, 0.6, 0.3) * exp(-sd * 7.0) * 0.6 + vec3(1.0, 0.9, 0.7) * smoothstep(0.04, 0.035, sd);
  float c = clouds(vec2(uv.x * 2.0, uv.y * 9.0), t, 0.4) * smoothstep(0.48, 0.2, uv.y);
  col = mix(col, mix(vec3(0.55, 0.3, 0.45), vec3(1.0, 0.6, 0.45), smoothstep(0.15, 0.45, uv.y)), c * 0.7);
  // A single tall peak and the ridges round the lake, in haze.
  float peak = 0.53 - 0.2 * exp(-pow((uv.x - 0.66) * 7.0, 2.0)) - 0.03 * ridged(vec2(uv.x * 6.0, 2.0));
  col = mix(col, mix(vec3(0.45, 0.3, 0.45), vec3(0.75, 0.5, 0.5), 0.4), smoothstep(peak, peak + 0.002, uv.y) * 0.85);
  float hills = rangeY(uv.x, 0.56, 0.05, 5.0, 4.0);
  col = mix(col, vec3(0.2, 0.13, 0.22), smoothstep(hills, hills + 0.002, uv.y));
  return col;
}

vec3 lake(vec2 uv, vec2 p, float t) {
  float horizon = 0.56;
  if (uv.y < horizon) return lakeSky(uv, t);
  // The water mirrors the sky, broken by ripples that are finer nearer to us.
  float dist = (uv.y - horizon) / (1.0 - horizon);
  float rip = noise(vec2(uv.x * 30.0 / (0.3 + dist), uv.y * 260.0 - t * 1.1)) - 0.5;
  vec2 m = vec2(uv.x + rip * 0.02 * dist, 2.0 * horizon - uv.y + rip * 0.01 * (0.2 + dist));
  vec3 col = lakeSky(m, t) * vec3(0.72, 0.68, 0.78);
  // Glitter on the sun's path.
  float path = exp(-pow((uv.x - 0.42) * (3.0 + dist * 2.0), 2.0));
  float glit = smoothstep(0.78, 0.95, noise(vec2(uv.x * 140.0, uv.y * 500.0 - t * 2.0)));
  col += vec3(1.0, 0.78, 0.5) * path * glit * 0.9;
  return col;
}

// ---------------------------------------------------------------- 9 Prayer flags

vec3 flagCol(float i) {
  float k = mod(i, 5.0);
  if (k < 1.0) return vec3(0.14, 0.34, 0.72);
  if (k < 2.0) return vec3(0.93, 0.93, 0.9);
  if (k < 3.0) return vec3(0.78, 0.15, 0.14);
  if (k < 4.0) return vec3(0.12, 0.55, 0.3);
  return vec3(0.95, 0.75, 0.12);
}

vec3 flags(vec2 uv, vec2 p, float t) {
  vec3 col = mix(vec3(0.33, 0.56, 0.86), vec3(0.8, 0.88, 0.96), smoothstep(0.0, 0.75, uv.y));
  float c = clouds(vec2(uv.x * 1.6, uv.y * 3.5), t, 0.45) * smoothstep(0.75, 0.2, uv.y);
  float shade = fbm(vec2(uv.x * 1.6, uv.y * 3.5) + vec2(0.0, 0.05));
  col = mix(col, mix(vec3(0.78, 0.82, 0.9), vec3(1.0), shade), c);
  col = mountains(col, uv, 0.88, 0.2, 2.2, 6.0, vec3(0.42, 0.5, 0.66), vec3(0.85, 0.88, 0.95), vec3(1.0), 0.1, vec3(0.75, 0.82, 0.92), 0.3, -1.0);
  // Two lines of flags, sagging between poles, fluttering in the wind.
  for (int l = 0; l < 2; l++) {
    float fl = float(l);
    float y0 = 0.08 + fl * 0.1;
    float lineY = y0 + 0.06 * (1.0 - pow((uv.x - 0.5 + fl * 0.1) * 2.0, 2.0)) + fl * 0.05 * uv.x;
    float fw = 0.07 + fl * 0.01;
    float fh = 0.075;
    float u = uv.x / fw + fl * 0.37;
    float id = floor(u);
    float fu = fract(u);
    float wave = sin(fu * 4.0 + t * 3.0 + id * 1.3) * 0.012 * fu + sin(t * 1.7 + id) * 0.004;
    float v = uv.y - lineY - wave;
    float inFlag = step(0.06, fu) * step(fu, 0.94) * step(0.0, v) * step(v, fh * (1.0 - 0.1 * fu));
    float fold = 0.78 + 0.22 * cos(fu * 4.0 + t * 3.0 + id * 1.3);
    vec3 fc = flagCol(id + fl * 2.0) * fold * (0.92 + 0.08 * noise(uv * vec2(400.0, 300.0)));
    col = mix(col, fc, inFlag);
    // The string.
    col = mix(col, vec3(0.3, 0.27, 0.22), smoothstep(0.0012, 0.0, abs(uv.y - lineY)));
  }
  return col;
}

// ---------------------------------------------------------------- 10 Dashain kites

vec3 kites(vec2 uv, vec2 p, float t) {
  vec3 col = mix(vec3(0.38, 0.62, 0.92), vec3(0.98, 0.86, 0.72), smoothstep(0.1, 0.95, uv.y));
  float c = clouds(vec2(uv.x * 1.4, uv.y * 3.0), t, 0.42) * smoothstep(0.85, 0.3, uv.y);
  float shade = fbm(vec2(uv.x * 1.4, uv.y * 3.0) + vec2(0.0, 0.06));
  col = mix(col, mix(vec3(0.8, 0.82, 0.88), vec3(1.0, 0.98, 0.95), shade), c * 0.9);
  // Distant hills and rooftops.
  float hy = rangeY(uv.x, 0.97, 0.06, 4.0, 2.0);
  col = mix(col, vec3(0.55, 0.58, 0.66), smoothstep(hy, hy + 0.002, uv.y));
  float aspect = uSize.x / uSize.y;
  for (int i = 0; i < 4; i++) {
    float fi = float(i);
    vec2 pos = vec2((0.2 + fi * 0.2 + 0.03 * sin(t * 0.5 + fi * 2.0)) * aspect, 0.18 + 0.12 * hash1(fi * 3.0) + 0.02 * sin(t * 0.7 + fi));
    float tilt = 0.25 * sin(t * 0.9 + fi * 1.7);
    float sz = 0.028 + 0.01 * hash1(fi * 5.0);
    vec2 q = rot(tilt) * (p - pos) / sz;
    // String down to the roofs.
    vec2 anchor = vec2((0.1 + hash1(fi * 7.0) * 0.8) * aspect, 1.05);
    vec2 a = pos + rot(-tilt) * vec2(0.0, sz * 1.2);
    float sd = 1.0;
    vec2 prev = a;
    for (int s = 1; s <= 6; s++) {
      float k = float(s) / 6.0;
      vec2 b = mix(a, anchor, k) + vec2(0.04 * sin(k * PI) * (hash1(fi) - 0.5), 0.05 * sin(k * PI));
      vec2 ab = b - prev;
      float hseg = clamp(dot(p - prev, ab) / dot(ab, ab), 0.0, 1.0);
      sd = min(sd, length(p - prev - ab * hseg));
      prev = b;
    }
    col = mix(col, vec3(0.35, 0.33, 0.32), smoothstep(0.0012, 0.0, sd) * 0.6);
    // The kite: a diamond, four panels lit differently, with a tail.
    float dia = abs(q.x) / 0.8 + (q.y < 0.0 ? -q.y / 0.75 : q.y / 1.25);
    vec3 k1 = mix(vec3(0.85, 0.2, 0.2), vec3(0.95, 0.6, 0.1), hash1(fi * 9.0));
    vec3 k2 = mix(vec3(0.15, 0.4, 0.8), vec3(0.5, 0.2, 0.6), hash1(fi * 11.0));
    vec3 kc = (q.x < 0.0) == (q.y < 0.0) ? k1 : k2;
    kc *= q.x < 0.0 ? 1.0 : 0.82;
    col = mix(col, kc, smoothstep(1.0, 0.94, dia));
    vec2 tq = q - vec2(0.15 * sin(q.y * 1.5 - t * 4.0 + fi), 1.25);
    float tail = smoothstep(0.08, 0.0, abs(tq.x)) * step(0.0, tq.y) * step(tq.y, 2.2);
    col = mix(col, k1, tail * 0.85);
  }
  return col;
}

// ---------------------------------------------------------------- 11 Jun-kiri (fireflies)

vec3 fireflies(vec2 uv, vec2 p, float t) {
  vec3 col = mix(vec3(0.02, 0.06, 0.08), vec3(0.06, 0.13, 0.1), smoothstep(0.0, 0.75, uv.y));
  col += starfield(p, t, 0.05) * smoothstep(0.5, 0.1, uv.y) * 0.6;
  // Layers of forest, each a little hazier.
  for (int i = 0; i < 3; i++) {
    float fi = float(i);
    float y = pinesY(uv.x, 0.62 + fi * 0.12, 0.16, 9.0 + fi * 4.0, fi * 13.0 + 1.0);
    vec3 tc = mix(vec3(0.07, 0.14, 0.12), vec3(0.01, 0.025, 0.02), fi / 2.0);
    col = mix(col, tc, smoothstep(y, y + 0.002, uv.y));
    // Mist between layers.
    float mist = fbm(vec2(p.x * 3.0 + t * 0.02 + fi, uv.y * 10.0)) * smoothstep(y - 0.02, y + 0.06, uv.y) * smoothstep(y + 0.16, y + 0.06, uv.y);
    col = mix(col, vec3(0.15, 0.25, 0.22), mist * 0.25 * (1.0 - fi * 0.3));
  }
  // Fireflies drifting and blinking, some near and soft.
  float aspect = uSize.x / uSize.y;
  for (int i = 0; i < 26; i++) {
    float fi = float(i);
    float depth = hash1(fi * 2.7);
    vec2 home = vec2(hash1(fi * 1.3) * aspect, 0.35 + 0.6 * hash1(fi * 4.1));
    vec2 pos = home + vec2(fbm3(vec2(t * 0.08, fi)) - 0.5, fbm3(vec2(fi, t * 0.07)) - 0.5) * 0.18;
    float blink = smoothstep(0.55, 0.9, sin(t * (0.8 + hash1(fi * 6.0)) + fi * 2.0) * 0.5 + 0.5);
    float d = length(p - pos);
    float r = mix(0.002, 0.009, depth * depth);
    float glow = exp(-d / (r * 3.5)) * 0.6 + smoothstep(r, r * 0.3, d);
    col += vec3(0.85, 1.0, 0.35) * glow * blink * mix(0.6, 1.0, depth);
  }
  return col;
}

void main() {
  vec2 fc = FlutterFragCoord().xy;
  vec2 uv = fc / uSize;
  vec2 p = vec2(uv.x * uSize.x / uSize.y, uv.y);
  float t = uTime;
  vec3 c;
  if (uKind < 0.5) c = himal(uv, p, t);
  else if (uKind < 1.5) c = diyo(uv, p, t);
  else if (uKind < 2.5) c = stars(uv, p, t);
  else if (uKind < 3.5) c = aurora(uv, p, t);
  else if (uKind < 4.5) c = monsoon(uv, p, t);
  else if (uKind < 5.5) c = gurans(uv, p, t);
  else if (uKind < 6.5) c = holi(uv, p, t);
  else if (uKind < 7.5) c = snowScene(uv, p, t);
  else if (uKind < 8.5) c = lake(uv, p, t);
  else if (uKind < 9.5) c = flags(uv, p, t);
  else if (uKind < 10.5) c = kites(uv, p, t);
  else c = fireflies(uv, p, t);
  // A fine grain, like a photo, so gradients don't band.
  c += (hash(fc + fract(t)) - 0.5) * 0.012;
  fragColor = vec4(clamp(c, 0.0, 1.0), 1.0);
}
