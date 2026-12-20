// Multibrot family.
// Change POWER to explore different members of z -> z^n + c.

#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uSize;
uniform vec2 uCenter;
uniform float uSpan;
uniform float uTime;
uniform float uIter;

out vec4 fragColor;

const int MAX_IT = 800;
const float POWER = 3.0;

vec2 complexPower(vec2 z, float n) {
  float radius = max(length(z), 1e-12);
  float angle = atan(z.y, z.x) * n;
  float magnitude = pow(radius, n);
  return magnitude * vec2(cos(angle), sin(angle));
}

void main() {
  vec2 c = uCenter + (FlutterFragCoord().xy - 0.5 * uSize)
      / min(uSize.x, uSize.y) * uSpan;

  vec2 z = vec2(0.0);
  float it = 0.0;
  float r2 = 0.0;

  for (int i = 0; i < MAX_IT; ++i) {
    if (float(i) >= uIter) break;
    z = complexPower(z, POWER) + c;
    r2 = dot(z, z);
    if (r2 > 256.0) break;
    it += 1.0;
  }

  vec3 color = vec3(0.020, 0.025, 0.040);
  if (r2 > 256.0) {
    float smoothIt = it + 1.0 - log2(max(1e-6, log(max(length(z), 1e-6)))) / log(POWER);
    float bands = 0.5 + 0.5 * cos(smoothIt * 0.11 - uTime * 0.18);
    vec3 palette = mix(vec3(0.15, 0.42, 0.78), vec3(0.96, 0.72, 0.35), bands);
    color = mix(color, palette, 1.0 - exp(-smoothIt * 0.065));
  }

  fragColor = vec4(color, 1.0);
}
