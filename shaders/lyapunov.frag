// Lyapunov fractal for a two-symbol logistic-map sequence.
// The parameter plane is scanned by the average logarithmic growth rate.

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

  float a = clamp(p.x, 0.0, 4.0);
  float b = clamp(p.y, 0.0, 4.0);
  float x = 0.5;
  float sum = 0.0;
  float count = 0.0;

  for (int i = 0; i < MAX_IT; ++i) {
    if (float(i) >= uIter) break;
    float parameter = (i % 2 == 0) ? a : b;
    x = parameter * x * (1.0 - x);
    float derivative = abs(parameter * (1.0 - 2.0 * x));
    sum += log(max(derivative, 1e-8));
    count += 1.0;
  }

  float exponent = sum / max(count, 1.0);
  float animated = exponent + 0.035 * sin(uTime * 0.25);
  vec3 stable = vec3(0.025, 0.035, 0.075);
  vec3 chaotic = vec3(0.95, 0.57, 0.22);
  vec3 color = animated < 0.0
      ? mix(stable, vec3(0.12, 0.52, 0.62), clamp(-animated * 0.55, 0.0, 1.0))
      : mix(vec3(0.10, 0.06, 0.16), chaotic, clamp(animated * 0.65, 0.0, 1.0));

  float bands = 0.5 + 0.5 * cos(exponent * 18.0);
  color *= 0.82 + 0.18 * bands;
  fragColor = vec4(color, 1.0);
}
