// Golden-mean Siegel-disk Julia set.
// c = λ/2 − λ²/4 with λ = e^(2πi/φ): the fixed point λ/2 has multiplier λ,
// so near it the map is (conjugate to) a rotation by the golden angle.

#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uSize;    // canvas size (logical px)
uniform vec2 uC;       // complex parameter c
uniform vec2 uCenter;  // world point at the centre of the canvas
uniform float uSpan;   // world units across the shorter canvas side
uniform float uTime;
uniform float uIter;   // iteration budget, grows as you zoom in

out vec4 fragColor;

const int MAX_IT = 560;

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 z = uCenter + (frag - 0.5 * uSize) / min(uSize.x, uSize.y) * uSpan;

  float it = 0.0;
  float escaped = 0.0;
  for (int i = 0; i < MAX_IT; i++) {
    if (float(i) >= uIter) break;
    z = vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) + uC;
    if (dot(z, z) > 256.0) {
      escaped = 1.0;
      break;
    }
    it += 1.0;
  }

  vec3 ink = vec3(0.027, 0.027, 0.035);
  vec3 col;
  if (escaped > 0.5) {
    float sm = it + 1.0 - log2(0.5 * log2(dot(z, z)));
    float edge = pow(clamp(sm / (uIter * 0.32), 0.0, 1.0), 0.6);
    float shimmer = 0.5 + 0.5 * cos(6.2831853 * (sm / 28.0 - uTime * 0.04));
    vec3 gold = mix(vec3(0.62, 0.42, 0.18), vec3(0.96, 0.86, 0.62), shimmer);
    col = mix(ink, gold, edge);
  } else {
    col = vec3(0.045, 0.04, 0.035); // filled Julia set
  }

  fragColor = vec4(col, 1.0);
}
