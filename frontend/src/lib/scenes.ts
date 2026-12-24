/**
 * The moving backgrounds, drawn by the graphics card. Each scene is a function
 * that returns light for a point on the screen; the shared part below turns
 * that into a dark or pale picture depending on the theme.
 */
export const SCENES = ["aurora", "waves", "stars"] as const;
export type Scene = (typeof SCENES)[number];

export const VERTEX = `
attribute vec2 corner;
void main() { gl_Position = vec4(corner, 0.0, 1.0); }`;

export const FRAGMENT = `
#ifdef GL_FRAGMENT_PRECISION_HIGH
precision highp float;
#else
precision mediump float;
#endif
uniform vec2 size;
uniform float time;
uniform float scene;
uniform float strength;
uniform float light;
uniform float density;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
  return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float cloud(vec2 p) {
  float sum = 0.0, scale = 0.5;
  for (int i = 0; i < 4; i++) {
    sum += noise(p) * scale;
    p = mat2(1.6, 1.2, -1.2, 1.6) * p + 7.3;
    scale *= 0.5;
  }
  return sum;
}

vec3 aurora(vec2 p) {
  float t = time * 0.035;
  vec2 bend = vec2(cloud(p * 0.9 + vec2(t, -t * 0.6)), cloud(p * 0.9 + vec2(-t * 0.7, t) + 5.2));
  float veil = cloud(p * vec2(1.1, 0.75) + bend * 2.4 + vec2(t * 0.8, 0.0));
  // A second, slower veil fills in whenever the first one drifts off screen.
  float under = cloud(p * 0.8 - bend * 1.6 + vec2(3.7, -t * 0.7));
  float hue = cloud(p * 0.6 - bend + t * 0.5 + 9.0);
  vec3 tint = mix(vec3(0.05, 0.30, 0.62), vec3(0.06, 0.52, 0.50), smoothstep(0.35, 0.6, hue));
  tint = mix(tint, vec3(0.36, 0.20, 0.70), smoothstep(0.45, 0.72, bend.y));
  float amount = pow(smoothstep(0.26, 0.8, veil), 1.5) + 0.55 * smoothstep(0.24, 0.72, under);
  return tint * amount;
}

vec3 waves(vec2 p) {
  float t = time * 0.11;
  vec3 sum = vec3(0.0);
  for (int i = 0; i < 9; i++) {
    float n = float(i);
    float y = sin(p.x * 1.1 + t + n * 0.16) * 0.24
            + sin(p.x * 2.1 - t * 0.7 + n * 0.23) * 0.10
            + (n - 4.0) * 0.05 * (1.0 + 0.8 * sin(p.x * 0.8 + t * 0.5));
    float gap = abs(p.y - y);
    vec3 tint = mix(vec3(0.08, 0.42, 0.75), vec3(0.42, 0.26, 0.80), n / 8.0);
    sum += tint * (0.0022 / (gap + 0.0035) + 0.045 * exp(-gap * 7.0));
  }
  return sum;
}

vec3 stars(vec2 p) {
  vec3 sum = vec3(0.05, 0.11, 0.26) * pow(cloud(p * 1.2 + time * 0.012), 2.0) * 1.9;
  for (int i = 0; i < 3; i++) {
    float layer = float(i);
    float scale = 7.0 + layer * 5.0;
    vec2 q = p * scale + vec2(time * (0.11 - layer * 0.025), time * 0.03) + layer * 17.0;
    vec2 cell = floor(q);
    float seed = hash(cell);
    vec2 place = 0.2 + 0.6 * vec2(hash(cell + 3.1), hash(cell + 8.7));
    float gap = length(fract(q) - place) / scale;
    float glimmer = 0.6 + 0.4 * sin(time * (0.25 + seed * 0.5) + seed * 40.0);
    float radius = 0.0011 + 0.0016 * fract(seed * 91.0);
    float star = smoothstep(radius * 1.8, 0.0, gap) + 0.12 * smoothstep(radius * 9.0, 0.0, gap);
    sum += mix(vec3(0.65, 0.80, 1.0), vec3(0.85, 0.78, 1.0), fract(seed * 57.0)) * star * glimmer * step(0.45, seed);
  }
  return sum;
}

void main() {
  // Measured in CSS pixels, so it looks the same on any screen density.
  vec2 p = (gl_FragCoord.xy / density - 0.5 * size) / clamp(min(size.x, size.y), 420.0, 900.0);
  vec3 glow = scene < 0.5 ? aurora(p) : scene < 1.5 ? waves(p) : stars(p);
  glow = min(glow, 1.0) * strength;

  vec3 dark = vec3(0.027, 0.031, 0.043) + glow * 0.62;
  float peak = max(glow.r, max(glow.g, glow.b));
  vec3 pale = vec3(1.0) - (peak * 1.12 - glow) * 0.42;

  // A trace of grain, too fine to see, keeps slow gradients from banding.
  float grain = (hash(gl_FragCoord.xy + fract(time)) - 0.5) / 160.0;
  gl_FragColor = vec4(mix(dark, pale, light) + grain, 1.0);
}`;
