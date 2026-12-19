// Chapter 1: Chaos game.
//
// Pick corners. Start anywhere. Roll a die, jump a fraction of the way to
// that corner, leave a dot. Repeat. For 3 corners and a half-way jump the dots
// draw the Sierpiński triangle: order out of pure luck.
//
// Rendering: dots live in per-corner ring buffers (Float32List, world
// coordinates) and are drawn with one drawRawPoints call per corner under a
// canvas transform, so the Dart side never touches screen coordinates.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'common.dart';

class ChaosModel extends ChapterModel {
  static const maxCorners = 6;
  static const cap = 16000; // dots kept per corner

  int n = 3;
  double ratio = 0.5; // fraction of the way we jump
  final List<Offset> corners = [];
  final List<Float32List> pts =
      List.generate(maxCorners, (_) => Float32List(cap * 2));
  final List<int> cnt = List.filled(maxCorners, 0);
  final List<int> head = List.filled(maxCorners, 0);

  double px = 0.25, py = 0.3; // the current point (world)
  double prevX = 0, prevY = 0;
  int last = -1; // corner chosen by the last jump
  int jumps = 0;
  double rate = 0; // jumps per second
  double _acc = 0;
  int _burn = 0;
  int grabbed = -1;
  final List<Offset> trail = [];
  final math.Random _rng = math.Random();

  ChaosModel() {
    _regular();
  }

  double get unit => size.shortestSide * 0.36;
  Offset get centre => size.center(Offset.zero);
  Offset toScreen(Offset w) => centre + w * unit;

  void _regular() {
    corners.clear();
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + 2 * math.pi * i / n;
      corners.add(Offset(math.cos(a), math.sin(a)));
    }
    _clearDots();
  }

  void _clearDots() {
    for (var i = 0; i < maxCorners; i++) {
      cnt[i] = 0;
      head[i] = 0;
    }
    px = 0.25;
    py = 0.3;
    last = -1;
    jumps = 0;
    trail.clear();
    _burn = rate >= 20 ? 6 : 0;
  }

  void _jump() {
    final k = _rng.nextInt(n);
    final c = corners[k];
    prevX = px;
    prevY = py;
    px += (c.dx - px) * ratio;
    py += (c.dy - py) * ratio;
    last = k;
    jumps++;
    if (_burn > 0) {
      _burn--;
      return;
    }
    final i = head[k];
    pts[k][i * 2] = px;
    pts[k][i * 2 + 1] = py;
    head[k] = (i + 1) % cap;
    if (cnt[k] < cap) cnt[k]++;
    if (rate < 20) {
      trail.add(Offset(px, py));
      if (trail.length > 40) trail.removeAt(0);
    }
  }

  int get total {
    var t = 0;
    for (var i = 0; i < n; i++) {
      t += cnt[i];
    }
    return t;
  }

  @override
  void tick(double dt) {
    if (rate <= 0) return;
    _acc += rate * dt;
    final want = _acc.floor();
    final k = math.min(want, 3000);
    _acc = want > 3000 ? 0 : _acc - k;
    for (var i = 0; i < k; i++) {
      _jump();
    }
  }

  void setCorners(int v) {
    if (v == n) return;
    n = v;
    _regular();
  }

  void setRatio(double v) {
    final r = (v * 100).round() / 100;
    if (r == ratio) return;
    ratio = r;
    _clearDots();
  }

  // interaction
  @override
  bool grab(Offset p) {
    for (var i = 0; i < n; i++) {
      if ((toScreen(corners[i]) - p).distance < 28) {
        grabbed = i;
        return true;
      }
    }
    return false;
  }

  @override
  void drag(Offset p, Offset delta) {
    if (grabbed < 0) return;
    corners[grabbed] = (p - centre) / unit;
    _clearDots();
  }

  @override
  void release() => grabbed = -1;

  @override
  void doubleTap() => _regular();

  // story
  @override
  List<String> get steps => const [
        'Put three dots on the page, like the corners of a triangle. Then pick a starting spot anywhere at all.',
        'Roll a die to pick a corner. Jump exactly halfway towards it and leave a dot. Then roll again, from where you landed.',
        'Now do it tens of thousands of times. It is pure luck, every jump random. Yet look what grows.',
        'A triangle made of triangles, made of triangles. Every little piece is a copy of the whole. Luck alone draws it.',
        'Your turn. Drag the corners, add more of them, or change how far each jump goes. Some settings make patterns, some just make a mess.',
      ];

  @override
  void onStep(int i) {
    if (i <= 3) {
      n = 3;
      ratio = 0.5;
      rate = const [0.0, 2.2, 90000.0, 90000.0][i];
      _regular();
      if (i == 0) {
        px = 0.25;
        py = 0.3;
      }
    }
    if (i == 4) rate = 90000;
  }

  @override
  List<Control> get controls => step == 4
      ? [
          Control('corners', () => n.toDouble(), 3, 6,
              (v) => setCorners(v.round()),
              divisions: 3, fmt: (v) => '${v.round()}'),
          Control('jump', () => ratio, 0.3, 0.8, setRatio,
              fmt: (v) => '${(v * 100).round()}%'),
        ]
      : const [];

  @override
  String get caption {
    if (step == 0) return 'start anywhere';
    if (rate < 20) {
      return last < 0 ? 'roll the die' : 'rolled corner ${last + 1}   ·   $jumps jumps';
    }
    final r = ratio;
    String pattern;
    if (n == 3 && (r - 0.5).abs() < 0.011) {
      pattern = 'three corners, halfway: the Sierpiński triangle';
    } else if (n == 4 && (r - 0.5).abs() < 0.011) {
      pattern = 'four corners, halfway: it just fills the square. Try 60%.';
    } else if (n == 5 && (r - 0.62).abs() < 0.021) {
      pattern = 'five corners, 62% (the golden ratio!): pentagons of pentagons';
    } else {
      pattern = '$n corners, jump ${(r * 100).round()}%';
    }
    return '$total dots   ·   $pattern';
  }

  @override
  List<String> get formula => [
        'p ← p + r · (corner − p)',
        'corner = a random one each time',
        'r = ${ratio.toStringAsFixed(2)}   (halfway is 0.5)',
      ];

  @override
  List<String> get gestures =>
      const ['drag a corner   move it', 'double-tap   reset the corners'];
}

class ChaosPainter extends CustomPainter {
  ChaosPainter(this.m) : super(repaint: m);
  final ChaosModel m;

  final Paint _bg = Paint()..color = Tone.bg;
  final Paint _poly = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.5
    ..color = Tone.faint;
  final Paint _pts = Paint();
  final Paint _ring = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.9;
  final Paint _fill = Paint();
  final Paint _ray = Paint()
    ..strokeWidth = 0.7
    ..color = const Color(0x80E88AA6);

  @override
  void paint(Canvas canvas, Size size) {
    m.size = size;
    canvas.drawRect(Offset.zero & size, _bg);
    final u = m.unit;
    final c = m.centre;

    // the polygon the corners make: a quiet guide
    final path = Path();
    for (var i = 0; i < m.n; i++) {
      final s = m.toScreen(m.corners[i]);
      if (i == 0) {
        path.moveTo(s.dx, s.dy);
      } else {
        path.lineTo(s.dx, s.dy);
      }
    }
    path.close();
    canvas.drawPath(path, _poly);

    // the dots, one batched call per corner
    final slow = m.rate < 20;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(u);
    _pts.strokeWidth = (slow ? 3.2 : 1.3) / u;
    for (var k = 0; k < m.n; k++) {
      final cn = m.cnt[k];
      if (cn == 0) continue;
      _pts.color = Tone.palette[k].withAlpha(slow ? 0xC0 : 0xD0);
      canvas.drawRawPoints(
          ui.PointMode.points, Float32List.sublistView(m.pts[k], 0, cn * 2), _pts);
    }
    canvas.restore();

    // slow mode: show the die roll and the halfway jump
    if (slow && m.last >= 0 && m.jumps > 0) {
      final from = m.toScreen(Offset(m.prevX, m.prevY));
      final to = m.toScreen(m.corners[m.last]);
      final now = m.toScreen(Offset(m.px, m.py));
      canvas.drawLine(from, to, _ray);
      _ring.color = Tone.rose.withAlpha(0xA0);
      canvas.drawCircle(from, 3.4, _ring);
      _fill.color = Tone.text;
      canvas.drawCircle(now, 3, _fill);
    } else if (m.step == 0) {
      // the starting spot
      final s = m.toScreen(Offset(m.px, m.py));
      _fill.color = Tone.text;
      canvas.drawCircle(s, 3, _fill);
    }

    // handles: the corners themselves
    for (var i = 0; i < m.n; i++) {
      final s = m.toScreen(m.corners[i]);
      final big = m.grabbed == i;
      _ring.color = Tone.palette[i];
      canvas.drawCircle(s, big ? 8 : 5.5, _ring);
      _fill.color = Tone.palette[i];
      canvas.drawCircle(s, 1.6, _fill);
    }
  }

  @override
  bool shouldRepaint(ChaosPainter old) => old.m != m;
}
