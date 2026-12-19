// A small Julia set drawn into a box: the shape owned by one chosen c.
// The box is addressed in the same pixel space as the canvas.

#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uOrigin;  // top-left of the box
uniform vec2 uBox;     // width, height of the box
uniform vec2 uC;       // the parameter c
uniform float uIter;
uniform float uTime;

out vec4 fragColor;

const int MAX_IT = 260;

void main() {
  vec2 local = FlutterFragCoord().xy - uOrigin;
  vec2 z = (local - 0.5 * uBox) / min(uBox.x, uBox.y) * 3.2;

  float it = 0.0;
  bool esc = false;
  for (int i = 0; i < MAX_IT; i++) {
    if (float(i) >= uIter) break;
    z = vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) + uC;
    if (dot(z, z) > 256.0) {
      esc = true;
      break;
    }
    it += 1.0;
  }

  vec3 ink = vec3(0.035, 0.035, 0.045);
  vec3 col = vec3(0.085, 0.075, 0.065); // the Julia set itself
  if (esc) {
    float sm = it + 1.0 - log2(0.5 * log2(dot(z, z)));
    float shimmer = 0.5 + 0.5 * cos(6.2831853 * (sm / 20.0 - uTime * 0.03));
    vec3 tint = mix(vec3(0.30, 0.55, 0.60), vec3(0.96, 0.84, 0.58), shimmer);
    float edge = 1.0 - exp(-sm * 0.10);
    col = mix(ink, tint, edge);
  }
  fragColor = vec4(col, 1.0);
}
