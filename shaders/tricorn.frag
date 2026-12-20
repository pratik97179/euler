// Tricorn fractal (Mandelbar).
// Complex conjugation at each iteration produces a threefold-symmetric boundary.

#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uSize;
uniform vec2 uCenter;
uniform float uSpan;
uniform float uTime;
uniform float uIter;

out vec4 fragColor;

const int MAX_IT = 850;

void main() {
  vec2 c = uCenter + (FlutterFragCoord().xy - 0.5 * uSize)
      / min(uSize.x, uSize.y) * uSpan;

  vec2 z = vec2(0.0);
  float it = 0.0;
  float r2 = 0.0;

  for (int i = 0; i < MAX_IT; ++i) {
    if (float(i) >= uIter) break;
    z = vec2(z.x * z.x - z.y * z.y, -2.0 * z.x * z.y) + c;
    r2 = dot(z, z);
    if (r2 > 256.0) break;
    it += 1.0;
  }

  vec3 insideColor = vec3(0.025, 0.030, 0.047);
  vec3 color = insideColor;
  if (r2 > 256.0) {
    float smoothIt = it + 1.0 - log2(max(1e-6, 0.5 * log2(r2)));
    float wave = 0.5 + 0.5 * cos(smoothIt * 0.095 + uTime * 0.16);
    vec3 a = vec3(0.20, 0.72, 0.68);
    vec3 b = vec3(0.78, 0.40, 0.82);
    color = mix(insideColor, mix(a, b, wave), 1.0 - exp(-smoothIt * 0.07));
  }

  fragColor = vec4(color, 1.0);
}
