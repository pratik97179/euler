// Chapter 4: Newton's fractal.
//
// Newton's method hunts for the places where a curve hits zero: make a guess,
// improve it with one simple formula, feed the result back in. Start from
// every point on the plane, colour it by the answer it ends at, and the
// borders between colours turn out to be a fractal: wherever two colours
// meet, every other colour squeezes in between.
//
// One step is  z ← z − 1 / Σ 1/(z − rₖ)  (that is z − p/p′ for p = Π(z − rₖ)).

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'common.dart';

class NewtonModel extends ChapterModel {
  static const maxRoots = 5;
  final Camera cam = Camera(cx: 0, cy: 0, span: 3.2, minSpan: 2e-3, maxSpan: 12);

  ui.FragmentShader? shader;
  String? shaderError;

  int n = 3;
  final List<Offset> roots = [];
  int grabbed = -1;
  bool color = false;

  // a guess walking towards an answer
  static const maxWalk = 48;
  final Float32List walk = Float32List(maxWalk * 2);
  int walkN = 0;
  int walkRoot = -1;
  double walkStart = 0;
  static const walkRate = 2.6; // hops per second
  bool demo = true;

  NewtonModel() {
    ui.FragmentProgram.fromAsset('shaders/newton.frag').then((p) {
      if (disposed) return;
      shader = p.fragmentShader();
    }, onError: (Object e) => shaderError = '$e');
    _regular();
    _startWalk(const Offset(0.42, 0.62));
  }

  @override
  void onSize(Size s) => cam.size = s;

  void _regular() {
    roots.clear();
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + 2 * math.pi * i / n;
      roots.add(Offset(math.cos(a), math.sin(a)));
    }
  }

  void setN(int v) {
    if (v == n) return;
    n = v;
    _regular();
    walkN = 0;
  }

  /// Run Newton's method from [z0] and remember every hop.
  void _startWalk(Offset z0) {
    var x = z0.dx, y = z0.dy;
    walk[0] = x;
    walk[1] = y;
    walkN = 1;
    walkRoot = -1;
    for (var i = 0; i < maxWalk - 1; i++) {
      var sx = 0.0, sy = 0.0;
      for (var k = 0; k < n; k++) {
        final ex = x - roots[k].dx, ey = y - roots[k].dy;
        final d = ex * ex + ey * ey;
        if (d < 1e-18) break;
        sx += ex / d;
        sy += -ey / d;
      }
      final sd = sx * sx + sy * sy;
      if (sd < 1e-24) break;
      // z -= 1 / s
      x -= sx / sd;
      y -= -sy / sd;
      walk[walkN * 2] = x;
      walk[walkN * 2 + 1] = y;
      walkN++;
      var hit = -1;
      for (var k = 0; k < n; k++) {
        final ex = x - roots[k].dx, ey = y - roots[k].dy;
        if (ex * ex + ey * ey < 1e-6) hit = k;
      }
      if (hit >= 0) {
        walkRoot = hit;
        break;
      }
      if (x * x + y * y > 1e6) break;
    }
    walkStart = time;
  }

  int get revealed =>
      math.min(((time - walkStart) * walkRate).floor() + 1, walkN);

  @override
  void tick(double dt) {
    cam.update(dt);
    // the demo walker restarts after a pause
    if (demo && time - walkStart > (walkN + 2) / walkRate) walkStart = time;
  }

  // interaction
  @override
  bool grab(Offset p) {
    for (var i = 0; i < n; i++) {
      final s = cam.toScreen(roots[i].dx, roots[i].dy);
      if ((s - p).distance < 30) {
        grabbed = i;
        return true;
      }
    }
    return false;
  }

  Offset? _walkFrom;

  @override
  void drag(Offset p, Offset delta) {
    if (grabbed < 0) return;
    roots[grabbed] = cam.toWorld(p);
    if (_walkFrom != null) {
      _startWalk(_walkFrom!);
      walkStart = time - 100;
    } else if (demo) {
      _startWalk(const Offset(0.42, 0.62));
    }
  }

  @override
  void release() => grabbed = -1;

  @override
  void tap(Offset p) {
    demo = false;
    _walkFrom = cam.toWorld(p);
    _startWalk(_walkFrom!);
  }

  @override
  void pan(Offset d) => cam.panPx(d);

  @override
  void zoom(Offset focal, double f) => cam.zoomAt(focal, f);

  @override
  void doubleTap() {
    cam.flyTo(0, 0, 3.2);
    _regular();
  }

  // story
  @override
  List<String> get steps => const [
        'Say you want to find where a curve crosses zero. Newton had a trick: make a guess, improve it with one simple formula, then feed the improvement back in. The three rings are the answers. Watch one guess hop towards the nearest.',
        'Now start a guess from every single point at once. Colour each point by the answer it ends up at, and make it brighter the faster it gets there.',
        'Look at the borders. Wherever two colours meet, the third squeezes in between, and it keeps happening however far you zoom. Tap anywhere to launch a guess and see where it lands.',
        'Your turn. Drag the rings to move the answers and the whole picture reshapes. Add more answers, or pinch to dive into a border.',
      ];

  @override
  void onStep(int i) {
    color = i >= 1;
    if (i == 0) {
      demo = true;
      _walkFrom = null;
      _startWalk(const Offset(0.42, 0.62));
    } else if (i == 1) {
      demo = false;
      walkN = 0;
      _walkFrom = null;
    } else if (i == 2) {
      demo = false;
    }
    if (i <= 2) {
      cam.flyTo(0, 0, 3.2);
    }
  }

  @override
  List<Control> get controls => step == 3
      ? [
          Control('answers', () => n.toDouble(), 3, 5, (v) => setN(v.round()),
              divisions: 2, fmt: (v) => '${v.round()}'),
        ]
      : const [];

  @override
  String get caption {
    if (shaderError != null) return 'shader error: $shaderError';
    if (walkN == 0) return '';
    final r = revealed;
    if (r < walkN) return 'hop $r';
    if (walkRoot >= 0) {
      return 'landed on answer ${walkRoot + 1} after ${walkN - 1} hops';
    }
    return 'wandered off without settling';
  }

  @override
  List<String> get formula => const [
        'new guess = z − p(z) / p′(z)',
        'p(z) = (z − a)(z − b)(z − c) …',
        'colour = which root the guesses end at',
      ];

  @override
  List<String> get gestures => const [
        'tap   launch a guess',
        'drag a ring   move an answer',
        'pinch · scroll   zoom',
        'drag   pan',
        'double-tap   reset',
      ];
}

class NewtonPainter extends CustomPainter {
  NewtonPainter(this.m) : super(repaint: m);
  final NewtonModel m;

  final Paint _bg = Paint()..color = Tone.bg;
  final Paint _shader = Paint();
  final Paint _axis = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.5
    ..color = Tone.faint;
  final Paint _path = Paint()
    ..strokeWidth = 0.9
    ..color = const Color(0xD0FFFFFF);
  final Paint _dots = Paint()
    ..strokeWidth = 3.2
    ..strokeCap = StrokeCap.round
    ..color = Colors.white;
  final Paint _ring = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.0;
  final Paint _fill = Paint();
  final Float32List _scr = Float32List(NewtonModel.maxWalk * 2);

  @override
  void paint(Canvas canvas, Size size) {
    m.size = size;
    final cam = m.cam;
    final sh = m.shader;
    if (m.color && sh != null) {
      sh
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, cam.cx)
        ..setFloat(3, cam.cy)
        ..setFloat(4, cam.span)
        ..setFloat(5, m.n.toDouble());
      for (var i = 0; i < NewtonModel.maxRoots; i++) {
        final r = i < m.n ? m.roots[i] : const Offset(1e3, 1e3);
        sh
          ..setFloat(6 + i * 2, r.dx)
          ..setFloat(7 + i * 2, r.dy);
      }
      _shader.shader = sh;
      canvas.drawRect(Offset.zero & size, _shader);
    } else {
      canvas.drawRect(Offset.zero & size, _bg);
      final o = cam.toScreen(0, 0);
      canvas.drawLine(Offset(0, o.dy), Offset(size.width, o.dy), _axis);
      canvas.drawLine(Offset(o.dx, 0), Offset(o.dx, size.height), _axis);
    }

    // the walking guess
    final k = m.revealed;
    if (m.walkN > 0 && k > 0) {
      for (var i = 0; i < k; i++) {
        final p = cam.toScreen(m.walk[i * 2], m.walk[i * 2 + 1]);
        _scr[i * 2] = p.dx;
        _scr[i * 2 + 1] = p.dy;
      }
      if (k > 1) {
        canvas.drawRawPoints(
            ui.PointMode.polygon, Float32List.sublistView(_scr, 0, k * 2), _path);
      }
      canvas.drawRawPoints(
          ui.PointMode.points, Float32List.sublistView(_scr, 0, k * 2), _dots);
      _ring.color = Colors.white;
      canvas.drawCircle(Offset(_scr[0], _scr[1]), 5, _ring);
    }

    // the answers: rings you can drag
    for (var i = 0; i < m.n; i++) {
      final s = cam.toScreen(m.roots[i].dx, m.roots[i].dy);
      _ring.color = Tone.palette[i];
      canvas.drawCircle(s, m.grabbed == i ? 10 : 7, _ring);
      _fill.color = Tone.bg;
      canvas.drawCircle(s, 3.2, _fill);
      _fill.color = Tone.palette[i];
      canvas.drawCircle(s, 1.6, _fill);
    }
  }

  @override
  bool shouldRepaint(NewtonPainter old) => old.m != m;
}
