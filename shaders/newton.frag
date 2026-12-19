// Newton's fractal. Start from every point z and repeat Newton's improvement
//   z <- z - p(z)/p'(z)    where p(z) = (z - r0)(z - r1)...
// Using p'/p = sum 1/(z - rk), one step is  z <- z - 1 / sum(1/(z - rk)).
// Colour = which root the guess ends at; darker = it took longer to get there.

#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uSize;
uniform vec2 uCenter;
uniform float uSpan;
uniform float uCount;   // number of roots, 3..5
uniform vec2 uR0;
uniform vec2 uR1;
uniform vec2 uR2;
uniform vec2 uR3;
uniform vec2 uR4;

out vec4 fragColor;

vec2 inv(vec2 a) {
  return vec2(a.x, -a.y) / dot(a, a);
}

vec2 rootAt(int k) {
  if (k == 0) return uR0;
  if (k == 1) return uR1;
  if (k == 2) return uR2;
  if (k == 3) return uR3;
  return uR4;
}

vec3 tintOf(int k) {
  if (k == 0) return vec3(0.93, 0.78, 0.48);
  if (k == 1) return vec3(0.91, 0.54, 0.65);
  if (k == 2) return vec3(0.56, 0.89, 0.85);
  if (k == 3) return vec3(0.73, 0.65, 0.94);
  return vec3(0.66, 0.84, 0.63);
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 z = uCenter + (frag - 0.5 * uSize) / min(uSize.x, uSize.y) * uSpan;
  int n = int(uCount + 0.5);

  float it = 0.0;
  int which = -1;
  for (int i = 0; i < 64; i++) {
    vec2 s = vec2(0.0);
    for (int k = 0; k < 5; k++) {
      if (k >= n) break;
      s += inv(z - rootAt(k));
    }
    float d = dot(s, s);
    if (d < 1e-24) break;
    z -= inv(s);

    for (int k = 0; k < 5; k++) {
      if (k >= n) break;
      vec2 e = z - rootAt(k);
      if (dot(e, e) < 1e-6) {
        which = k;
      }
    }
    if (which >= 0) break;
    it += 1.0;
  }

  vec3 ink = vec3(0.027, 0.027, 0.035);
  vec3 col = ink;
  if (which >= 0) {
    float s = exp(-it * 0.11);
    col = mix(ink, tintOf(which), 0.14 + 0.86 * s);
  }
  fragColor = vec4(col, 1.0);
}
