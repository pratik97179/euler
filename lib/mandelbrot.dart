// Chapter 3: Mandelbrot.
//
// One tiny machine: take z, square it, add c. Start at 0 and repeat.
// The Mandelbrot set is the map of every c whose path stays close forever.
// Each c also owns a Julia set (same machine, different starting points);
// the small box shows it live while you drag c around.
//
// GPU: mandelbrot.frag (the map) and julia_inset.frag (the box).
// CPU: just the orbit of the chosen c (≤120 points), a few microseconds.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'common.dart';

class MandelModel extends ChapterModel {
  final Camera cam = Camera(cx: -0.5, cy: 0, span: 3.0, minSpan: 1e-4, maxSpan: 6);

  ui.FragmentShader? mShader, jShader;
  String? shaderError;

  Offset c = const Offset(-0.4, 0.35);
  static const orbMax = 120;
  final Float32List orbit = Float32List(orbMax * 2);
  int orbN = 0;
  bool bounded = true;
  int escapeAt = 0;
  double orbitStart = 0;
  double orbitRate = 2;
  bool grabbedC = false;

  MandelModel() {
    ui.FragmentProgram.fromAsset('shaders/mandelbrot.frag').then((p) {
      if (disposed) return;
      mShader = p.fragmentShader();
    }, onError: (Object e) => shaderError = '$e');
    ui.FragmentProgram.fromAsset('shaders/julia_inset.frag').then((p) {
      if (disposed) return;
      jShader = p.fragmentShader();
    }, onError: (Object e) => shaderError = '$e');
    _computeOrbit();
  }

  @override
  void onSize(Size s) => cam.size = s;

  bool get showMap => step >= 1;
  bool get showJulia => step >= 3;

  double get iterations =>
      (140 + 70 * (math.log(3.0 / cam.span) / math.ln2)).clamp(140.0, 650.0).toDouble();

  int get revealed {
    final k = ((time - orbitStart) * orbitRate).floor() + 1;
    return math.min(k, orbN);
  }

  void _computeOrbit() {
    var x = 0.0, y = 0.0;
    orbit[0] = 0;
    orbit[1] = 0;
    orbN = 1;
    bounded = true;
    escapeAt = 0;
    for (var i = 0; i < 400; i++) {
      final nx = x * x - y * y + c.dx;
      y = 2 * x * y + c.dy;
      x = nx;
      if (orbN < orbMax) {
        orbit[orbN * 2] = x;
        orbit[orbN * 2 + 1] = y;
        orbN++;
      }
      if (x * x + y * y > 16) {
        bounded = false;
        escapeAt = i + 1;
        break;
      }
    }
  }

  void _setC(Offset w, {required bool instant}) {
    c = w;
    _computeOrbit();
    orbitStart = instant ? time - 100 : time;
  }

  @override
  void tick(double dt) => cam.update(dt);

  // interaction
  @override
  bool grab(Offset p) {
    final s = cam.toScreen(c.dx, c.dy);
    if ((s - p).distance < 30) {
      grabbedC = true;
      return true;
    }
    return false;
  }

  @override
  void drag(Offset p, Offset delta) => _setC(cam.toWorld(p), instant: true);

  @override
  void release() => grabbedC = false;

  @override
  void tap(Offset p) => _setC(cam.toWorld(p), instant: false);

  @override
  void pan(Offset d) => cam.panPx(d);

  @override
  void zoom(Offset focal, double f) => cam.zoomAt(focal, f);

  @override
  void doubleTap() => cam.flyTo(-0.5, 0, 3.0);

  // story
  @override
  List<String> get steps => const [
        'Here is a tiny machine. Take a number, square it, then add c. Feed the answer back in and repeat. Watch the path: does it fly off, or stay close?',
        'Now try every possible c at once. Paint it black if the path stays close forever, and a colour if it escapes (brighter means it escaped more slowly). The black shape is the Mandelbrot set.',
        'Tap anywhere to test another c. Inside the black, the path curls inwards and settles. Outside, it shoots away.',
        'Every c also owns a shape of its own, shown in the small box. Drag the dot and watch it change. Inside the black it is one piece. Outside, it shatters into dust.',
        'Fly to this bulb. Its path cycles through 3 points, and its shape has 3 ears. Each bulb on the edge has its own count.',
        'Explore. Pinch or scroll to dive in, drag to move. Everything you find in here is made by that one tiny rule.',
      ];

  @override
  void onStep(int i) {
    orbitRate = i == 0 ? 2.0 : 12.0;
    orbitStart = time;
    if (i == 0) {
      cam.flyTo(-0.5, 0, 3.0);
      _setC(const Offset(-0.4, 0.35), instant: false);
    } else if (i == 2) {
      // a point just outside, so the first tap tells a story
      _setC(const Offset(0.35, 0.45), instant: false);
    } else if (i == 4) {
      _setC(const Offset(-0.1226, 0.7449), instant: false);
      cam.flyTo(-0.1226, 0.7449, 0.45);
    } else if (i == 5) {
      cam.flyTo(-0.5, 0, 3.0);
    } else if (i == 1 || i == 3) {
      cam.flyTo(-0.5, 0, 3.0);
    }
  }

  @override
  String get caption {
    if (shaderError != null) return 'shader error: $shaderError';
    final cc = 'c = ${fmtC(c.dx, c.dy)}';
    if (bounded) return '$cc\nstays close   ·   in the set';
    return '$cc\nescapes after $escapeAt steps   ·   outside';
  }

  @override
  List<String> get formula => [
        'z ↦ z² + c,   start at z = 0',
        'in the set  ⇔  |z| never grows without bound',
        'c = ${fmtC(c.dx, c.dy)}',
        'zoom ×${(3.0 / cam.span).toStringAsFixed(cam.span < 0.3 ? 0 : 1)}',
      ];

  @override
  List<String> get gestures => const [
        'tap   try a new c',
        'drag the dot   move c live',
        'pinch · scroll   zoom',
        'drag   pan',
        'double-tap   reset view',
      ];
}

class MandelPainter extends CustomPainter {
  MandelPainter(this.m) : super(repaint: m);
  final MandelModel m;

  final Paint _bg = Paint()..color = Tone.bg;
  final Paint _shader = Paint();
  final Paint _axis = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.5
    ..color = Tone.faint;
  final Paint _path = Paint()
    ..strokeWidth = 0.8
    ..color = const Color(0xB0E88AA6);
  final Paint _dots = Paint()
    ..strokeWidth = 3.4
    ..strokeCap = StrokeCap.round
    ..color = Tone.rose;
  final Paint _ring = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.9;
  final Paint _fill = Paint();
  final Paint _boxLine = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.6
    ..color = Tone.line;
  final Float32List _scr = Float32List(MandelModel.orbMax * 2);

  late final TextPainter _cLabel = _label('c');
  late final TextPainter _boxLabel = _label('the shape c owns');

  static TextPainter _label(String s) => TextPainter(
        text: TextSpan(
          text: s,
          style: const TextStyle(
              color: Tone.dim,
              fontSize: 10,
              fontWeight: FontWeight.w300,
              fontStyle: FontStyle.italic,
              letterSpacing: 0.5),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

  Rect _box(Size size) {
    final b = (size.shortestSide * 0.32).clamp(110.0, 210.0).toDouble();
    return Rect.fromLTWH(size.width - 18 - b, 78, b, b);
  }

  @override
  void paint(Canvas canvas, Size size) {
    m.size = size;
    final cam = m.cam;

    // ── the map ───────────────────────────────────────────────────────────
    final ms = m.mShader;
    if (m.showMap && ms != null) {
      ms
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, cam.cx)
        ..setFloat(3, cam.cy)
        ..setFloat(4, cam.span)
        ..setFloat(5, m.time)
        ..setFloat(6, m.iterations);
      _shader.shader = ms;
      canvas.drawRect(Offset.zero & size, _shader);
    } else {
      canvas.drawRect(Offset.zero & size, _bg);
      // a plain number plane: axes and the unit circle
      final o = cam.toScreen(0, 0);
      canvas.drawLine(Offset(0, o.dy), Offset(size.width, o.dy), _axis);
      canvas.drawLine(Offset(o.dx, 0), Offset(o.dx, size.height), _axis);
      canvas.drawCircle(o, cam.scale, _axis);
      canvas.drawCircle(o, cam.scale * 2, _axis);
    }

    // ── the path of c ─────────────────────────────────────────────────────
    final k = m.revealed;
    for (var i = 0; i < k; i++) {
      final p = cam.toScreen(m.orbit[i * 2].toDouble(), m.orbit[i * 2 + 1].toDouble());
      _scr[i * 2] = p.dx;
      _scr[i * 2 + 1] = p.dy;
    }
    if (k > 1) {
      canvas.drawRawPoints(
          ui.PointMode.polygon, Float32List.sublistView(_scr, 0, k * 2), _path);
      canvas.drawRawPoints(
          ui.PointMode.points, Float32List.sublistView(_scr, 0, k * 2), _dots);
    }
    // the start (0) and c itself
    final zero = cam.toScreen(0, 0);
    _ring.color = Tone.dim;
    canvas.drawCircle(zero, 3.2, _ring);
    final cs = cam.toScreen(m.c.dx, m.c.dy);
    _ring.color = Tone.rose;
    canvas.drawCircle(cs, m.grabbedC ? 9 : 6.5, _ring);
    _fill.color = Tone.rose;
    canvas.drawCircle(cs, 1.8, _fill);
    _cLabel.paint(canvas, cs + const Offset(9, -16));

    // ── the Julia box ─────────────────────────────────────────────────────
    final js = m.jShader;
    if (m.showJulia && js != null) {
      final r = _box(size);
      js
        ..setFloat(0, r.left)
        ..setFloat(1, r.top)
        ..setFloat(2, r.width)
        ..setFloat(3, r.height)
        ..setFloat(4, m.c.dx)
        ..setFloat(5, m.c.dy)
        ..setFloat(6, 200)
        ..setFloat(7, m.time);
      _shader.shader = js;
      canvas.drawRect(r, _shader);
      canvas.drawRect(r, _boxLine);
      _boxLabel.paint(canvas, Offset(r.left, r.bottom + 6));
    }
  }

  @override
  bool shouldRepaint(MandelPainter old) => old.m != m;
}
