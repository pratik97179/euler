// The Mandelbrot set. Every pixel is a number c; we feed 0 through
// z -> z*z + c and watch whether it escapes. Black = stays close forever.

#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uSize;    // canvas size (logical px)
uniform vec2 uCenter;  // world point at the centre of the canvas
uniform float uSpan;   // world units across the shorter canvas side
uniform float uTime;
uniform float uIter;   // iteration budget, grows as you zoom

out vec4 fragColor;

const int MAX_IT = 700;

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 c = uCenter + (frag - 0.5 * uSize) / min(uSize.x, uSize.y) * uSpan;

  // skip the two big bulbs: we know they never escape
  float x = c.x - 0.25;
  float q = x * x + c.y * c.y;
  bool inside = q * (q + x) < 0.25 * c.y * c.y;
  vec2 d = c + vec2(1.0, 0.0);
  if (dot(d, d) < 0.0625) inside = true;

  vec2 z = vec2(0.0);
  float it = 0.0;
  bool esc = false;
  if (!inside) {
    for (int i = 0; i < MAX_IT; i++) {
      if (float(i) >= uIter) break;
      z = vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) + c;
      if (dot(z, z) > 256.0) {
        esc = true;
        break;
      }
      it += 1.0;
    }
  }

  vec3 ink = vec3(0.027, 0.027, 0.035);
  vec3 col = vec3(0.045, 0.04, 0.035); // inside the set
  if (esc) {
    float sm = it + 1.0 - log2(0.5 * log2(dot(z, z)));
    float shimmer = 0.5 + 0.5 * cos(6.2831853 * (sm / 26.0 - uTime * 0.03));
    vec3 tint = mix(vec3(0.30, 0.55, 0.60), vec3(0.96, 0.84, 0.58), shimmer);
    float edge = 1.0 - exp(-sm * 0.085);
    col = mix(ink, tint, edge);
  }
  fragColor = vec4(col, 1.0);
}
