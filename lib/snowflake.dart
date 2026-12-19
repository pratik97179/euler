// Chapter 2: Snowflake (Koch curve).
//
// Cut every edge in three, build a small bump on the middle third, repeat.
// The outline grows by 4/3 each round (so it ends up infinite) while the area
// stays under 8/5 of the starting triangle.
//
// A fractional "rounds" value morphs smoothly between levels: the bump height
// is scaled by the fractional part, so nothing pops.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'common.dart';

/// Points of the Koch snowflake outline for an integer [level] (closed
/// polyline, circumradius 1). Used by the home screen preview as well.
Float32List kochPoints(int level) {
  var src = Float32List((3 * math.pow(4, level).toInt() + 1) * 2);
  var dst = Float32List((3 * math.pow(4, level).toInt() + 1) * 2);
  _fillBase(src);
  var n = 4;
  final sign = _bumpSign(src);
  for (var l = 0; l < level; l++) {
    n = _refine(src, n, dst, 1.0, sign);
    final t = src;
    src = dst;
    dst = t;
  }
  return Float32List.sublistView(src, 0, n * 2);
}

void _fillBase(Float32List a) {
  const angles = [-math.pi / 2, math.pi / 6, 5 * math.pi / 6];
  for (var i = 0; i < 3; i++) {
    a[i * 2] = math.cos(angles[i]);
    a[i * 2 + 1] = math.sin(angles[i]);
  }
  a[6] = a[0];
  a[7] = a[1];
}

double _bumpSign(Float32List base) {
  // choose the rotation direction that pushes the bump away from the centre
  final ax = base[0], ay = base[1], bx = base[2], by = base[3];
  final dx = (bx - ax) / 3, dy = (by - ay) / 3;
  final p1x = ax + dx, p1y = ay + dy;
  final midx = ax + 1.5 * dx, midy = ay + 1.5 * dy;
  const s3 = 0.8660254037844386;
  final px = p1x + 0.5 * dx - s3 * dy;
  final py = p1y + s3 * dx + 0.5 * dy;
  final far = px * px + py * py;
  final mid = midx * midx + midy * midy;
  return far > mid ? 1.0 : -1.0;
}

/// Replace every segment of [src] by four, with the bump grown to fraction [f].
int _refine(Float32List src, int n, Float32List dst, double f, double sign) {
  const s3 = 0.8660254037844386;
  var m = 0;
  for (var i = 0; i < n - 1; i++) {
    final ax = src[i * 2], ay = src[i * 2 + 1];
    final bx = src[i * 2 + 2], by = src[i * 2 + 3];
    final dx = (bx - ax) / 3, dy = (by - ay) / 3;
    final p1x = ax + dx, p1y = ay + dy;
    final p2x = ax + 2 * dx, p2y = ay + 2 * dy;
    final midx = ax + 1.5 * dx, midy = ay + 1.5 * dy;
    final fullx = p1x + 0.5 * dx - sign * s3 * dy;
    final fully = p1y + sign * s3 * dx + 0.5 * dy;
    final peakx = midx + f * (fullx - midx);
    final peaky = midy + f * (fully - midy);
    dst[m * 2] = ax;
    dst[m * 2 + 1] = ay;
    dst[m * 2 + 2] = p1x;
    dst[m * 2 + 3] = p1y;
    dst[m * 2 + 4] = peakx;
    dst[m * 2 + 5] = peaky;
    dst[m * 2 + 6] = p2x;
    dst[m * 2 + 7] = p2y;
    m += 4;
  }
  dst[m * 2] = src[(n - 1) * 2];
  dst[m * 2 + 1] = src[(n - 1) * 2 + 1];
  return m + 1;
}

class SnowflakeModel extends ChapterModel {
  static const maxLevel = 6;

  double t = 0; // rounds shown (0..6)
  double target = 0;
  double ruler = 0.5; // length of the divider, in side-lengths of the start triangle
  double zoomK = 1;
  Offset panPx = Offset.zero;

  final Float32List _a = Float32List((3 * 16384 * 4 + 8) * 2);
  final Float32List _b = Float32List((3 * 16384 * 4 + 8) * 2);
  Float32List cur = Float32List(8);
  int n = 0;
  double _built = -1;
  double maxR = 1;
  late final double _sign;

  // ruler marks
  final Float32List marks = Float32List(6000 * 2);
  int markN = 0;
  double measured = 0;
  double _markedRuler = -1;

  SnowflakeModel() {
    final base = Float32List(8);
    _fillBase(base);
    _sign = _bumpSign(base);
    _rebuild();
  }

  double get baseScale => size.shortestSide * 0.36;
  Offset get centre => size.center(Offset.zero) + panPx;
  double get scale => baseScale * zoomK;

  void _rebuild() {
    final lvl = t.floor().clamp(0, maxLevel).toInt();
    final f = lvl >= maxLevel ? 0.0 : t - lvl;
    var src = _a, dst = _b;
    _fillBase(src);
    var cnt = 4;
    for (var l = 0; l < lvl; l++) {
      cnt = _refine(src, cnt, dst, 1.0, _sign);
      final tmp = src;
      src = dst;
      dst = tmp;
    }
    if (f > 1e-4) {
      cnt = _refine(src, cnt, dst, f, _sign);
      src = dst;
    }
    cur = src;
    n = cnt;
    _built = t;

    var r2 = 0.0;
    for (var i = 0; i < n; i++) {
      final x = cur[i * 2], y = cur[i * 2 + 1];
      final d = x * x + y * y;
      if (d > r2) r2 = d;
    }
    maxR = math.sqrt(r2);
    _markedRuler = -1; // re-measure
  }

  /// Walk a divider of the given [ruler] size along the outline.
  void _measure() {
    var cx = cur[0], cy = cur[1];
    markN = 0;
    marks[0] = cx;
    marks[1] = cy;
    markN = 1;
    var steps = 0;
    final r2 = ruler * ruler;
    for (var i = 1; i < n; i++) {
      final x = cur[i * 2], y = cur[i * 2 + 1];
      final dx = x - cx, dy = y - cy;
      if (dx * dx + dy * dy >= r2) {
        steps++;
        cx = x;
        cy = y;
        if (markN < 6000) {
          marks[markN * 2] = x;
          marks[markN * 2 + 1] = y;
          markN++;
        }
      }
    }
    measured = steps * ruler;
    _markedRuler = ruler;
  }

  @override
  void tick(double dt) {
    if ((t - target).abs() > 1e-4) {
      final dir = target > t ? 1.0 : -1.0;
      t += dir * math.min((target - t).abs(), dt * 0.9);
    } else {
      t = target;
    }
    if ((t - _built).abs() > 1e-4) _rebuild();
    if (step == 4 && _markedRuler != ruler) _measure();
  }

  // interaction
  @override
  void pan(Offset d) => panPx += d;

  @override
  void zoom(Offset focal, double f) {
    final newK = (zoomK * f).clamp(0.5, 40.0).toDouble();
    final k = newK / zoomK;
    final c = size.center(Offset.zero);
    // keep the point under the fingers fixed
    panPx = (focal - c) * (1 - k) + panPx * k;
    zoomK = newK;
  }

  @override
  void doubleTap() {
    zoomK = 1;
    panPx = Offset.zero;
  }

  // story
  @override
  List<String> get steps => const [
        'Start with a plain triangle.',
        'Take each edge and cut it into three equal parts. On the middle part, build a small triangular bump.',
        'Now do the same thing to every new edge. And again. And again.',
        'Every round makes the outline a third longer, so it ends up infinitely long. Yet the shape never leaves this circle, and its area stops growing.',
        'Try measuring the outline with a ruler. A smaller ruler squeezes into more wiggles, so the answer keeps growing. Real coastlines do this too.',
        'Your turn. Slide the rounds, then pinch to look closer.',
      ];

  @override
  void onStep(int i) {
    const targets = [0.0, 1.0, 4.0, 6.0, 5.0];
    if (i < targets.length) target = targets[i];
    if (i == 4) _markedRuler = -1;
    if (i <= 4) doubleTap();
  }

  @override
  List<Control> get controls {
    if (step == 4) {
      return [
        Control('ruler', () => math.log(ruler) / math.ln10, -1.7, -0.1, (v) {
          ruler = math.pow(10, v).toDouble();
        }, fmt: (v) => math.pow(10, v).toStringAsFixed(2)),
      ];
    }
    if (step == 5) {
      return [
        Control('rounds', () => target, 0, 6, (v) => target = v,
            fmt: (v) => v.toStringAsFixed(1)),
      ];
    }
    return const [];
  }

  @override
  String get caption {
    if (step == 4) {
      return 'ruler ${ruler.toStringAsFixed(2)}   →   outline measures '
          '${measured.toStringAsFixed(1)}';
    }
    final len = math.pow(4 / 3, t);
    final area = 1 + 0.6 * (1 - math.pow(4 / 9, t));
    return 'outline  ×${len.toStringAsFixed(2)} longer   ·   '
        'area  ×${area.toStringAsFixed(2)}  (never past 1.60)';
  }

  @override
  List<String> get formula => const [
        'each round: 4 pieces, each ⅓ as long',
        'outline after n rounds = (4/3)ⁿ → ∞',
        'area → 8/5 of the first triangle',
      ];

  @override
  List<String> get gestures => const [
        'pinch · scroll   zoom',
        'drag   move',
        'double-tap   reset view',
      ];
}

class SnowflakePainter extends CustomPainter {
  SnowflakePainter(this.m) : super(repaint: m);
  final SnowflakeModel m;

  final Paint _bg = Paint()..color = Tone.bg;
  final Paint _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..color = Tone.gold;
  final Paint _ghost = Paint()
    ..style = PaintingStyle.stroke
    ..color = Tone.line;
  final Paint _ruler = Paint()
    ..strokeCap = StrokeCap.round
    ..color = Tone.rose;
  final Paint _circle = Paint()
    ..style = PaintingStyle.stroke
    ..color = Tone.ghost;

  @override
  void paint(Canvas canvas, Size size) {
    m.size = size;
    canvas.drawRect(Offset.zero & size, _bg);
    final s = m.scale;
    final c = m.centre;

    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(s);

    // the triangle we started from
    _ghost.strokeWidth = 0.6 / s;
    final base = Float32List(8);
    _fillBase(base);
    canvas.drawRawPoints(ui.PointMode.polygon, base, _ghost);

    if (m.step == 3) {
      _circle.strokeWidth = 0.7 / s;
      canvas.drawCircle(Offset.zero, m.maxR, _circle);
    }

    _line.strokeWidth = (m.n > 3000 ? 0.8 : 1.1) / s;
    canvas.drawRawPoints(
        ui.PointMode.polygon, Float32List.sublistView(m.cur, 0, m.n * 2), _line);

    if (m.step == 4 && m.markN > 1) {
      _ruler.strokeWidth = 0.9 / s;
      canvas.drawRawPoints(ui.PointMode.polygon,
          Float32List.sublistView(m.marks, 0, m.markN * 2), _ruler);
      _ruler.strokeWidth = 3.2 / s;
      canvas.drawRawPoints(ui.PointMode.points,
          Float32List.sublistView(m.marks, 0, m.markN * 2), _ruler);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(SnowflakePainter old) => old.m != m;
}
