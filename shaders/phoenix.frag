// Phoenix fractal.
// A delayed feedback term couples the current orbit to its previous position.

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
const vec2 FEEDBACK = vec2(-0.5, 0.0);

void main() {
  vec2 c = uCenter + (FlutterFragCoord().xy - 0.5 * uSize)
      / min(uSize.x, uSize.y) * uSpan;

  vec2 z = vec2(0.0);
  vec2 previous = vec2(0.0);
  float it = 0.0;
  float r2 = 0.0;

  for (int i = 0; i < MAX_IT; ++i) {
    if (float(i) >= uIter) break;
    vec2 nextZ = vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y)
        + c + vec2(FEEDBACK.x * previous.x - FEEDBACK.y * previous.y,
                   FEEDBACK.x * previous.y + FEEDBACK.y * previous.x);
    previous = z;
    z = nextZ;
    r2 = dot(z, z);
    if (r2 > 256.0) break;
    it += 1.0;
  }

  vec3 color = vec3(0.018, 0.025, 0.035);
  if (r2 > 256.0) {
    float smoothIt = it + 1.0 - log2(max(1e-6, 0.5 * log2(r2)));
    float pulse = 0.5 + 0.5 * sin(smoothIt * 0.08 + uTime * 0.2);
    vec3 palette = mix(vec3(0.10, 0.55, 0.50), vec3(0.90, 0.38, 0.28), pulse);
    color = mix(color, palette, 1.0 - exp(-smoothIt * 0.06));
  }

  fragColor = vec4(color, 1.0);
}
