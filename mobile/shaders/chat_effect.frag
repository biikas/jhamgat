#version 460 core
// Chat effects, drawn over the whole chat for five seconds.
// uKind: 0 thunder, 1 rain, 2 lava, 3 fire, 4 snow, 5 fireworks. uTime: seconds since the effect started.
// uFade: 0..1 envelope (in, hold, out). Output is premultiplied; rgb above alpha adds light.
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform float uFade;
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
  for (int i = 0; i < 5; i++) { v += a * noise(p); p = p * 2.02 + vec2(11.3, 7.7); a *= 0.5; }
  return v;
}
float fbm3(vec2 p) {
  float v = 0.0, a = 0.5;
  for (int i = 0; i < 3; i++) { v += a * noise(p); p = p * 2.03 + vec2(5.1, 1.3); a *= 0.5; }
  return v;
}

// Premultiplied layers.
vec4 layer(vec3 c, float a) { a = clamp(a, 0.0, 1.0); return vec4(c * a, a); }
vec4 over(vec4 top, vec4 bot) { return top + bot * (1.0 - top.a); }

// ---------------------------------------------------------------- lightning

// The bolt's x (px) at height y (px): jagged straight segments over a slow wander, like real lightning.
float boltX(float y, float seed, float x0, float drift) {
  float L = 26.0;
  float i = floor(y / L), f = fract(y / L);
  float a = x0 + drift * i * L + (fbm3(vec2(i * 0.11, seed)) - 0.5) * 220.0 + (hash1(seed + i * 1.37) - 0.5) * 30.0;
  float b = x0 + drift * (i + 1.0) * L + (fbm3(vec2((i + 1.0) * 0.11, seed)) - 0.5) * 220.0 + (hash1(seed + (i + 1.0) * 1.37) - 0.5) * 30.0;
  float l = 7.0;
  float j = floor(y / l), g = fract(y / l);
  float fine = mix(hash1(seed * 3.1 + j), hash1(seed * 3.1 + j + 1.0), g) - 0.5;
  return mix(a, b, f) + fine * 6.0;
}

// Light from one bolt (main channel or branch) at pixel px.
vec3 boltLight(vec2 px, float seed, float x0, float drift, float y0, float y1, float bright) {
  if (px.y < y0 - 40.0 || px.y > y1 + 60.0) return vec3(0.0);
  float y = clamp(px.y, y0, y1);
  float x = boltX(y, seed, x0, drift);
  float slope = (boltX(y + 2.0, seed, x0, drift) - boltX(y - 2.0, seed, x0, drift)) / 4.0;
  float d = length(vec2((px.x - x) / sqrt(1.0 + slope * slope), px.y - y));
  float taper = mix(1.0, 0.35, clamp((y - y0) / max(y1 - y0, 1.0), 0.0, 1.0));
  float core = exp(-d / (1.8 * taper + 0.4));
  float glow = exp(-d / 13.0) * 1.2;
  float halo = exp(-d / 95.0) * 0.7;
  return (vec3(1.0) * core * 3.0 + vec3(0.75, 0.8, 1.0) * glow + vec3(0.5, 0.55, 1.0) * halo) * bright * mix(0.5, 1.0, taper);
}

// A strike flickers: a few quick pulses over ~0.4 s.
float strikeEnv(float dt) {
  if (dt < 0.0 || dt > 0.7) return 0.0;
  float e = exp(-dt * 6.5);
  float pulses = 0.55 + 0.45 * step(0.5, fract(dt * 11.0 + 0.2));
  return e * mix(pulses, 1.0, step(0.32, dt));
}

float rainStreaks(vec2 px, float t, float cell, float speed, float len, float seed) {
  vec2 q = px;
  q.x += q.y * 0.14; // slant
  float col = floor(q.x / cell);
  float r = hash(vec2(col, seed));
  if (r < 0.45) return 0.0;
  float span = uSize.y * 0.55;
  float y = fract((q.y + t * speed * (0.85 + 0.3 * r)) / span + r * 9.0) * span;
  float x = (fract(q.x / cell) - 0.5) * cell;
  float w = smoothstep(1.3, 0.0, abs(x));
  return w * smoothstep(0.0, len * 0.3, y) * smoothstep(len, len * 0.4, y);
}

vec4 thunder(vec2 px, vec2 uv, float t) {
  float aspect = uSize.x / uSize.y;
  // The sky goes dark.
  vec4 c = layer(vec3(0.035, 0.04, 0.075), 0.58 + 0.12 * (1.0 - uv.y));
  // Heavy clouds rolling along the top.
  float cn = fbm(vec2(uv.x * aspect * 2.3 + t * 0.06, uv.y * 3.6 - t * 0.02));
  float cloud = smoothstep(0.62, 0.05, uv.y + (cn - 0.5) * 0.38);
  vec3 cloudCol = mix(vec3(0.07, 0.075, 0.1), vec3(0.24, 0.25, 0.32), cn);
  c = over(layer(cloudCol, cloud * 0.92), c);
  // Strikes.
  vec3 light = vec3(0.0);
  float flash = 0.0;
  for (int i = 0; i < 4; i++) {
    float fi = float(i);
    float T = 0.25 + fi * 1.08 + (hash1(fi * 7.3) - 0.5) * 0.35;
    float env = strikeEnv(t - T);
    if (env <= 0.0) continue;
    float seed = fi * 13.7 + 2.0;
    float x0 = uSize.x * (0.18 + 0.64 * hash1(seed));
    float y1 = uSize.y * (0.5 + 0.38 * hash1(seed + 2.0));
    float drift = (hash1(seed + 4.0) - 0.5) * 0.25;
    light += boltLight(px, seed, x0, drift, -20.0, y1, env);
    for (int b = 0; b < 3; b++) {
      float fb = float(b);
      float by = y1 * (0.18 + 0.5 * hash1(seed + fb * 3.3));
      float bx = boltX(by, seed, x0, drift);
      float dir = hash1(seed + fb * 5.1) > 0.5 ? 1.0 : -1.0;
      float blen = uSize.y * (0.08 + 0.16 * hash1(seed + fb * 7.7));
      light += boltLight(px, seed + 50.0 + fb * 9.0, bx - dir * 0.0, dir * (0.45 + 0.4 * hash1(seed + fb)), by, by + blen, env * 0.55);
    }
    // The clouds light up from inside around the strike, and the whole chat flashes.
    float near = exp(-abs(px.x - x0) / (uSize.x * 0.45));
    light += vec3(0.55, 0.6, 0.85) * cloud * cn * env * near * 1.3;
    flash = max(flash, env);
  }
  light += vec3(0.55, 0.6, 0.8) * flash * flash * 0.85;
  // Rain.
  float r = rainStreaks(px, t, 9.0, 1600.0, 46.0, 1.0) * 0.35 + rainStreaks(px, t, 15.0, 2100.0, 70.0, 2.0) * 0.5;
  c = over(layer(vec3(0.75, 0.8, 0.92), r), c);
  c.rgb += light;
  c.a = clamp(c.a + max(max(light.r, light.g), light.b) * 0.5, 0.0, 1.0);
  return c;
}

// ---------------------------------------------------------------- rain

vec4 rain(vec2 px, vec2 uv, float t) {
  vec4 c = layer(vec3(0.12, 0.16, 0.24), 0.22 + 0.1 * uv.y);
  // Mist drifting low.
  float mist = fbm(vec2(uv.x * 2.5 + t * 0.08, uv.y * 3.0 - t * 0.03));
  c = over(layer(vec3(0.6, 0.65, 0.74), mist * 0.22 * smoothstep(0.2, 1.0, uv.y)), c);
  // Rain at three depths.
  float far = rainStreaks(px, t, 7.0, 1300.0, 34.0, 3.0);
  float mid = rainStreaks(px, t, 12.0, 1800.0, 60.0, 4.0);
  float nearR = rainStreaks(px + vec2(3.0, 0.0), t, 21.0, 2400.0, 95.0, 5.0);
  c = over(layer(vec3(0.82, 0.86, 0.95), far * 0.28 + mid * 0.42 + nearR * 0.6), c);
  // Drops gathering on the glass, some sliding down.
  float cs = 46.0;
  vec2 cell = floor(px / cs);
  float h = hash(cell + 3.0);
  float appear = smoothstep(h * 3.2, h * 3.2 + 0.25, t);
  float slide = step(0.8, hash(cell + 9.0));
  vec2 ctr = (cell + 0.25 + 0.5 * vec2(hash(cell + 1.0), hash(cell + 2.0))) * cs;
  ctr.y += slide * max(t - h * 3.2 - 0.6, 0.0) * 60.0 * (0.5 + hash(cell + 4.0));
  float rad = 2.5 + 5.5 * hash(cell + 5.0);
  vec2 dp = (px - ctr) * vec2(1.0, 0.85);
  float d = length(dp);
  float body = smoothstep(rad, rad - 1.2, d) * appear;
  float rim = smoothstep(rad - 2.5, rad - 0.6, d) * body;
  float spec = smoothstep(rad * 0.35, 0.0, length(dp + vec2(rad * 0.35, rad * 0.4))) * body;
  float under = smoothstep(rad * 0.5, rad * 0.9, length(dp - vec2(0.0, rad * 0.3))) * body * step(0.0, dp.y);
  // Sliding drops leave a wet trail.
  float trail = slide * appear * smoothstep(2.2, 0.0, abs(px.x - ctr.x)) * step(ctr.y - 150.0, px.y) * step(px.y, ctr.y) * 0.22;
  c = over(layer(vec3(0.62, 0.68, 0.78), body * 0.12 + trail), c);
  c = over(layer(vec3(0.05, 0.07, 0.1), rim * smoothstep(0.0, -rad, dp.y) * 0.4), c);
  c = over(layer(vec3(0.9, 0.95, 1.0), under * 0.35), c);
  c = over(layer(vec3(1.0), spec * 0.9), c);
  // A distant flash once.
  float fl = strikeEnv(t - 2.3) * 0.25;
  c.rgb += vec3(0.6, 0.65, 0.8) * fl;
  return c;
}

// ---------------------------------------------------------------- fire

vec3 blackbody(float v) {
  vec3 c = mix(vec3(0.3, 0.02, 0.0), vec3(0.85, 0.14, 0.02), smoothstep(0.0, 0.28, v));
  c = mix(c, vec3(1.0, 0.45, 0.04), smoothstep(0.22, 0.5, v));
  c = mix(c, vec3(1.0, 0.78, 0.3), smoothstep(0.48, 0.78, v));
  return mix(c, vec3(1.0, 0.96, 0.82), smoothstep(0.8, 1.0, v));
}

vec4 fire(vec2 px, vec2 uv, float t) {
  float aspect = uSize.x / uSize.y;
  float h = 1.0 - uv.y;
  float x = uv.x * aspect;
  float rise = smoothstep(0.0, 1.0, t) * (0.6 + 0.4 * uFade);
  // The wall's height varies along it: several big tongues, slowly changing.
  float top = (0.2 + 0.26 * fbm3(vec2(x * 2.2, t * 0.45))) * rise + 0.015;
  float k = h / top;
  // Turbulence rushing upwards, warped so the tongues twist and split.
  vec2 q = vec2(x * 8.0, h * 6.0 - t * 4.8);
  vec2 w = vec2(fbm3(q * 0.45 + vec2(0.0, -t * 1.3)), fbm3(q * 0.45 + vec2(3.7, -t * 1.1)));
  float n = fbm(q + (w - 0.5) * 2.6);
  float v = (1.0 - k) * 1.35 + (n - 0.5) * 1.9 * smoothstep(0.0, 0.6, k);
  v = clamp(v, 0.0, 1.2);
  // A warm haze low down, so the flames read on a light chat.
  vec4 c = layer(vec3(0.16, 0.05, 0.02), 0.38 * smoothstep(top * 1.8, 0.0, h) * rise);
  // Thin dark smoke curling off the tips.
  float sm = fbm(vec2(x * 3.0 + t * 0.15, h * 3.2 - t * 0.9));
  float smoke = smoothstep(0.5, 0.75, sm) * smoothstep(top * 0.7, top * 1.1, h) * smoothstep(top * 2.4, top * 1.2, h) * rise;
  c = over(layer(vec3(0.12, 0.1, 0.09), smoke * 0.6), c);
  // Flames: crisp edges, white-yellow at the roots, orange, then deep red at the tips.
  float a = smoothstep(0.06, 0.3, v);
  vec3 col = blackbody(clamp(0.15 + v * 0.75, 0.0, 0.9));
  c = over(layer(col, a), c);
  c.rgb += blackbody(0.85) * smoothstep(0.8, 1.15, v) * 0.2;
  // Firelight thrown up over the chat.
  c.rgb += vec3(1.0, 0.38, 0.08) * exp(-max(h - top, 0.0) * 3.5) * 0.14 * rise;
  // Embers rising and swaying.
  vec2 g = vec2(px.x / 24.0 + sin(px.y / 55.0 + t * 2.2) * 0.45, (uSize.y - px.y) / 24.0 - t * 6.0);
  vec2 gi = floor(g);
  float eh = hash(gi);
  vec2 eo = vec2(hash(gi + 1.0), hash(gi + 2.0)) * 0.6 + 0.2;
  vec2 ed = (fract(g) - eo) * vec2(1.0, 0.4);
  float ember = step(0.94, eh) * smoothstep(0.1, 0.0, length(ed)) * smoothstep(top * 3.5, top * 0.8, h) * rise;
  ember *= 0.55 + 0.45 * sin(t * 22.0 + eh * 50.0);
  c = over(layer(vec3(1.0, 0.66, 0.2), ember), c);
  c.rgb += vec3(1.0, 0.5, 0.1) * ember * 0.7;
  return c;
}

// ---------------------------------------------------------------- lava

vec2 voronoi(vec2 x, float t) {
  vec2 n = floor(x), f = fract(x);
  float f1 = 8.0, f2 = 8.0;
  for (int j = -1; j <= 1; j++) {
    for (int i = -1; i <= 1; i++) {
      vec2 g = vec2(float(i), float(j));
      vec2 o = vec2(hash(n + g), hash(n + g + 17.0));
      o = 0.5 + 0.38 * sin(t * 0.4 + TAU * o);
      float d = length(g + o - f);
      if (d < f1) { f2 = f1; f1 = d; } else if (d < f2) { f2 = d; }
    }
  }
  return vec2(f1, f2);
}

vec4 lava(vec2 px, vec2 uv, float t) {
  float aspect = uSize.x / uSize.y;
  float h = 1.0 - uv.y;
  float x = uv.x * aspect;
  float level = 0.34 * smoothstep(0.0, 1.8, t) * (0.6 + 0.4 * uFade);
  // A heaving surface, with bubbles that swell and pop.
  float surf = level + 0.012 * sin(x * 11.0 + t * 1.7) + 0.025 * (fbm3(vec2(x * 3.0, t * 0.35)) - 0.5);
  float bubble = 0.0;
  for (int i = 0; i < 5; i++) {
    float fi = float(i);
    float ph = fract(t * 0.45 + hash1(fi * 3.1));
    float bx = (0.1 + 0.8 * hash1(fi * 5.7 + floor(t * 0.45 + hash1(fi * 3.1)))) * aspect;
    float r = 0.035 + 0.03 * hash1(fi * 9.1);
    float grow = smoothstep(0.0, 0.8, ph) * step(ph, 0.85);
    float dx = (x - bx) / r;
    bubble = max(bubble, sqrt(max(1.0 - dx * dx, 0.0)) * r * 0.3 * grow);
  }
  surf += bubble;
  float inside = smoothstep(surf + 0.003, surf - 0.003, h);
  // Below the surface: cooled crust plates drifting on molten rock, glowing through the cracks.
  vec2 vq = vec2(x * 11.0 + t * 0.35, h * 11.0 + sin(x * 3.0 + t * 0.3) * 0.4);
  vq += (vec2(fbm3(vq * 1.3), fbm3(vq * 1.3 + 7.0)) - 0.5) * 0.9; // wobbly, natural plate edges
  vec2 v = voronoi(vq, t);
  vec2 v2 = voronoi(vq * 2.7 + 3.0, t * 1.3);
  float crack = v.y - v.x;
  float fine = v2.y - v2.x;
  float width = 0.6 + 0.8 * fbm3(vq * 0.8 + t * 0.2); // cracks open and close along their length
  float pools = smoothstep(0.4, 0.6, fbm3(vec2(x * 2.6 - t * 0.25, h * 3.5 + t * 0.08)));
  float heat = clamp(exp(-crack * 24.0 / width) * 0.85 + exp(-fine * 34.0) * 0.25 * (1.0 - smoothstep(0.0, 0.5, crack)), 0.0, 1.0);
  float depth = clamp((surf - h) / 0.05, 0.0, 1.0);
  float rough = fbm(vq * 3.1);
  vec3 crust = vec3(0.05, 0.025, 0.02) + vec3(0.14, 0.04, 0.015) * rough + vec3(0.35, 0.06, 0.0) * exp(-crack * 7.0) * 0.5;
  vec3 molten = blackbody(0.32 + 0.45 * heat);
  vec3 flow = blackbody(0.42 + 0.3 * fbm(vec2(x * 9.0 - t * 0.6, h * 22.0)));
  float glowAmt = clamp(heat * 1.25 + (1.0 - depth) * 0.6, 0.0, 1.0);
  vec3 lavaCol = mix(mix(crust, molten, glowAmt), flow, pools * 0.85);
  vec4 c = layer(vec3(0.2, 0.04, 0.01), 0.3 * smoothstep(level + 0.5, level, h) * (1.0 - inside));
  // Heat haze and smoke above.
  float sm = fbm3(vec2(x * 2.0, h * 3.0 - t * 0.5));
  c = over(layer(vec3(0.15, 0.08, 0.06), sm * 0.4 * smoothstep(surf + 0.35, surf + 0.03, h) * (1.0 - inside)), c);
  c = over(layer(lavaCol, inside), c);
  // Bright molten skin at the edge, glow above it.
  float rim = smoothstep(0.012, 0.0, abs(h - surf));
  c.rgb += vec3(1.0, 0.5, 0.1) * rim * 0.8 + molten * heat * inside * 0.2;
  c.rgb += vec3(1.0, 0.3, 0.05) * exp(-max(h - surf, 0.0) * 9.0) * (1.0 - inside) * 0.35;
  c.a = clamp(c.a + rim * 0.8, 0.0, 1.0);
  // Sparks spitting up from the surface.
  vec2 g = vec2(px.x / 22.0, (uSize.y - px.y) / 22.0 - t * 4.0);
  vec2 gi = floor(g);
  float sp = step(0.955, hash(gi + 4.0)) * smoothstep(0.13, 0.0, length((fract(g) - 0.5) * vec2(1.0, 0.5)));
  sp *= (1.0 - inside) * smoothstep(surf + 0.3, surf, h);
  c = over(layer(vec3(1.0, 0.7, 0.25), sp), c);
  c.rgb += vec3(1.0, 0.5, 0.1) * sp * 0.6;
  return c;
}

// ---------------------------------------------------------------- snow

vec4 snow(vec2 px, vec2 uv, float t) {
  // A cold blue dusk, so the snow shows on a light chat.
  vec4 c = layer(mix(vec3(0.12, 0.17, 0.3), vec3(0.24, 0.31, 0.45), uv.y), 0.4);
  float flakes = 0.0;
  for (int i = 0; i < 4; i++) {
    float fi = float(i);
    float depth = fi / 3.0; // 0 far .. 1 near
    float cs = mix(22.0, 74.0, depth);
    float speed = mix(45.0, 150.0, depth);
    vec2 p = px;
    p.y -= t * speed;
    p.x += sin(t * (0.6 + 0.4 * depth) + px.y / 90.0 + fi * 2.0) * mix(6.0, 22.0, depth);
    vec2 cell = floor(p / cs);
    float hh = hash(cell + fi * 31.0);
    if (hh < mix(0.35, 0.72, depth)) continue;
    vec2 o = (vec2(hash(cell + 2.0 + fi), hash(cell + 5.0 + fi)) * 0.6 + 0.2) * cs;
    float d = length(p - cell * cs - o);
    float r = mix(1.3, 5.5, depth) * (0.7 + 0.6 * hash(cell + 8.0));
    float soft = mix(0.6, 3.5, depth * depth); // near flakes are out of focus
    float f = smoothstep(r + soft, r - soft * 0.3, d) * mix(0.75, 0.85, depth);
    flakes = max(flakes, f);
  }
  c = over(layer(vec3(1.0), flakes), c);
  // Snow settling along the bottom.
  float aspect = uSize.x / uSize.y;
  float pile = (0.03 + 0.02 * fbm3(vec2(uv.x * aspect * 4.0, 1.0))) * smoothstep(0.3, 4.0, t);
  float hb = 1.0 - uv.y;
  float inPile = smoothstep(pile + 0.004, pile - 0.002, hb);
  vec3 pileCol = mix(vec3(0.78, 0.85, 0.96), vec3(1.0), smoothstep(0.0, pile, hb));
  c = over(layer(pileCol, inPile), c);
  // Frost creeping in from the corners.
  vec2 e = min(uv, 1.0 - uv) * vec2(aspect, 1.0);
  float cx = max(0.22 - e.x, 0.0), cy = max(0.22 - e.y, 0.0);
  float corner = sqrt(cx * cy); // only near a corner: both edges close
  float fr = fbm(px / 9.0);
  float grow = smoothstep(0.0, 3.5, t);
  float frost = smoothstep(0.2 - 0.12 * grow, 0.24 - 0.12 * grow, corner + (fr - 0.5) * 0.05) * step(0.001, corner);
  c = over(layer(vec3(0.88, 0.94, 1.0), frost * (0.45 + 0.4 * fr)), c);
  return c;
}

// ---------------------------------------------------------------- fireworks

vec3 burstHue(float s) {
  float k = floor(hash1(s) * 6.0);
  if (k < 1.0) return vec3(1.0, 0.78, 0.3);  // gold
  if (k < 2.0) return vec3(1.0, 0.25, 0.3);  // red
  if (k < 3.0) return vec3(0.35, 1.0, 0.45); // green
  if (k < 4.0) return vec3(0.4, 0.6, 1.0);   // blue
  if (k < 5.0) return vec3(1.0, 0.35, 0.9);  // pink
  return vec3(0.95, 0.95, 1.0);              // silver
}

vec4 fireworks(vec2 px, vec2 uv, float t) {
  // Night falls over the chat.
  vec4 c = layer(mix(vec3(0.008, 0.012, 0.045), vec3(0.035, 0.025, 0.08), uv.y), 0.88);
  vec2 sg = floor(px / 6.0);
  float star = step(0.997, hash(sg)) * (0.45 + 0.45 * sin(t * 3.0 + hash(sg + 1.0) * 40.0)) * smoothstep(1.6, 0.0, length(fract(px / 6.0) - 0.5) * 6.0);
  vec3 light = vec3(star * 0.6);
  float H = uSize.y;
  for (int b = 0; b < 6; b++) {
    float fb = float(b);
    float T = 0.05 + fb * 0.7 + (hash1(fb * 2.3) - 0.5) * 0.3; // launch
    float tau = t - T - 0.6;                                    // time since burst
    if (t < T || tau > 2.6) continue;
    float seed = fb * 11.0 + 3.0;
    vec3 hue = burstHue(seed);
    vec2 ctr = vec2(uSize.x * (0.18 + 0.64 * hash1(seed + 1.0)), H * (0.16 + 0.3 * hash1(seed + 2.0)));
    if (tau < 0.0) {
      // The rocket climbing, with a sparkling tail.
      float k = (t - T) / 0.6;
      vec2 start = vec2(ctr.x + (hash1(seed + 5.0) - 0.5) * 60.0, H + 10.0);
      vec2 pos = mix(start, ctr, 1.0 - (1.0 - k) * (1.0 - k));
      float dx = abs(px.x - pos.x + (px.y - pos.y) * (start.x - ctr.x) / (start.y - ctr.y));
      float along = px.y - pos.y;
      float tail = exp(-dx / 1.5) * step(0.0, along) * exp(-along / 70.0);
      float head = exp(-length(px - pos) / 2.5);
      light += vec3(1.0, 0.8, 0.5) * (tail * 0.8 + head * 2.0);
      continue;
    }
    // Burst: stars flung out in every direction (a sphere seen flat, so the disc fills in), slowed by the air,
    // falling under gravity, each drawing a streak of light behind it, then twinkling out.
    float N = 84.0;
    float speed = H * (0.3 + 0.12 * hash1(seed + 3.0));
    float drag = 2.4;
    float life = exp(-tau * 1.0) * smoothstep(2.6, 1.5, tau);
    float reach = (1.0 - exp(-drag * tau)) / drag;
    float tp = max(tau - 0.12, 0.0);
    float reachP = (1.0 - exp(-drag * tp)) / drag;
    vec2 grav = vec2(0.0, 0.11 * H * tau * tau);
    vec2 gravP = vec2(0.0, 0.11 * H * tp * tp);
    vec2 rel = px - ctr - grav;
    float idx = floor(atan(rel.y, rel.x) / TAU * N + 0.5);
    for (int k = -1; k <= 1; k++) {
      float i = idx + float(k);
      float ii = mod(i, N);
      float a = i / N * TAU + (hash1(seed + ii) - 0.5) * 0.09;
      float sp = speed * mix(0.35, 1.0, sqrt(hash1(seed + ii * 1.7)));
      vec2 dir = vec2(cos(a), sin(a)) * sp;
      vec2 head = ctr + dir * reach + grav;
      vec2 tail = ctr + dir * reachP + gravP;
      vec2 ab = head - tail;
      float hseg = clamp(dot(px - tail, ab) / max(dot(ab, ab), 0.001), 0.0, 1.0);
      float dseg = length(px - tail - ab * hseg);
      float dh = length(px - head);
      float tw = tau > 1.0 ? step(0.4, hash(vec2(ii, floor(t * 16.0) + seed))) : 1.0;
      light += (vec3(1.0) * exp(-dh / 1.3) * 1.6 + hue * exp(-dh / 5.0) * 0.8 + hue * exp(-dseg / 1.1) * hseg * hseg * 0.7) * life * tw;
    }
    // The flash lights up the sky around it.
    light += hue * exp(-length(px - ctr) / (H * 0.25)) * exp(-tau * 4.0) * 0.5;
  }
  c.rgb += light;
  c.a = clamp(c.a + max(max(light.r, light.g), light.b) * 0.3, 0.0, 1.0);
  return c;
}

void main() {
  vec2 px = FlutterFragCoord().xy;
  vec2 uv = px / uSize;
  float t = uTime;
  vec4 c;
  if (uKind < 0.5) c = thunder(px, uv, t);
  else if (uKind < 1.5) c = rain(px, uv, t);
  else if (uKind < 2.5) c = lava(px, uv, t);
  else if (uKind < 3.5) c = fire(px, uv, t);
  else if (uKind < 4.5) c = snow(px, uv, t);
  else c = fireworks(px, uv, t);
  fragColor = c * uFade;
}
