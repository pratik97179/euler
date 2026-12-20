// Magnetic fractal, Type I.
// The orbit is iterated through a rational map; singularities create the basins.

#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uSize;
uniform vec2 uCenter;
uniform float uSpan;
uniform float uTime;
uniform float uIter;

out vec4 fragColor;

const int MAX_IT = 420;

vec2 cMul(vec2 a, vec2 b) {
  return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x);
}

vec2 cDiv(vec2 a, vec2 b) {
  return vec2(a.x * b.x + a.y * b.y, a.y * b.x - a.x * b.y)
      / max(dot(b, b), 1e-12);
}

void main() {
  vec2 c = uCenter + (FlutterFragCoord().xy - 0.5 * uSize)
      / min(uSize.x, uSize.y) * uSpan;

  vec2 z = c;
  float it = 0.0;
  float residual = 1e6;
  bool converged = false;

  for (int i = 0; i < MAX_IT; ++i) {
    if (float(i) >= uIter) break;

    vec2 z2 = cMul(z, z);
    vec2 numerator = z2 + c - vec2(1.0, 0.0);
    vec2 denominator = 2.0 * z + c - vec2(2.0, 0.0);
    if (dot(denominator, denominator) < 1e-12) break;

    z = cDiv(numerator, denominator);
    residual = length(cMul(z, z) + c - vec2(1.0, 0.0));
    it += 1.0;

    if (residual < 1e-4) {
      converged = true;
      break;
    }
    if (dot(z, z) > 1e8) break;
  }

  float shade = exp(-it * 0.035);
  float contour = 0.5 + 0.5 * cos(log(max(residual, 1e-7)) * 2.0 + uTime * 0.12);
  vec3 basin = mix(vec3(0.10, 0.35, 0.62), vec3(0.82, 0.55, 0.22), contour);
  vec3 color = converged ? mix(vec3(0.018, 0.022, 0.035), basin, 0.25 + 0.75 * shade)
                         : vec3(0.012, 0.014, 0.024);

  fragColor = vec4(color, 1.0);
}
