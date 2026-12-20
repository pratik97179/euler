// Burning Ship fractal.
// The absolute-value fold makes the ship's hull and branching structure.

#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uSize;
uniform vec2 uCenter;
uniform float uSpan;
uniform float uTime;
uniform float uIter;

out vec4 fragColor;

const int MAX_IT = 900;

void main() {
  vec2 p = uCenter + (FlutterFragCoord().xy - 0.5 * uSize)
      / min(uSize.x, uSize.y) * uSpan;

  vec2 z = vec2(0.0);
  float it = 0.0;
  float r2 = 0.0;

  for (int i = 0; i < MAX_IT; ++i) {
    if (float(i) >= uIter) break;
    z = vec2(z.x * z.x - z.y * z.y, 2.0 * abs(z.x * z.y)) + p;
    r2 = dot(z, z);
    if (r2 > 256.0) break;
    it += 1.0;
  }

  vec3 base = vec3(0.018, 0.022, 0.035);
  vec3 color = base;
  if (r2 > 256.0) {
    float smoothIt = it + 1.0 - log2(max(1e-6, 0.5 * log2(r2)));
    float bands = 0.5 + 0.5 * cos(smoothIt * 0.075 - uTime * 0.22);
    vec3 palette = mix(vec3(0.10, 0.34, 0.55), vec3(0.96, 0.55, 0.22), bands);
    float glow = 1.0 - exp(-smoothIt * 0.055);
    color = mix(base, palette, glow);
  }

  fragColor = vec4(color, 1.0);
}
