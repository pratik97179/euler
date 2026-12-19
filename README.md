# fractals

Five interactive chapters, written in plain language. Each one has a short story (use the dots and arrows at the bottom), then everything is yours to play with.

| # | chapter | what you do |
|---|---|---|
| 01 | **chaos game** | Roll a die, jump toward a corner, leave a dot. Luck draws a perfect triangle. Drag the corners, add more, change the jump. |
| 02 | **snowflake** | Add bumps to every edge, round after round. See why the outline is infinite while the area is not. Measure it with a ruler. |
| 03 | **mandelbrot** | Tap a number `c` to watch its path. Drag it to see its own shape (a Julia set) change live. Zoom forever. |
| 04 | **newton** | Guesses that hunt for answers split the plane into colours with an infinitely fractal border. Drag the answers, tap to launch a guess. |
| 05 | **golden** | The golden spiral that zooms forever, and a golden Julia set whose points hop by the golden angle. |

Tap the ⓘ in any chapter for the same ideas written as symbols.

## Gestures

pinch / scroll = zoom · drag = move · tap = chapter-specific action · double-tap = reset view · drag a ring/dot/corner = move it

## Layout

```
lib/main.dart        app entry
lib/hub.dart         home grid + previews
lib/common.dart      palette, camera, ChapterShell (gestures, story card, sliders)
lib/chaos.dart       01
lib/snowflake.dart   02
lib/mandelbrot.dart  03   shaders/mandelbrot.frag, julia_inset.frag
lib/newton.dart      04   shaders/newton.frag
lib/golden.dart      05   shaders/siegel.frag
```

## Run

```
flutter run --profile
flutter run -d web-server --web-port 8080
```

Shaders use 32-bit floats, so the Mandelbrot map is crisp to about ×30,000 zoom.
