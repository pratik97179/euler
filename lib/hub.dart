// Home: a quiet grid of five chapters, each with a small line drawing made
// from the real maths (dots of the chaos game, the Koch outline, contour
// lines of the Mandelbrot set, the Newton basins, the golden squares).

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'chaos.dart';
import 'common.dart';
import 'golden.dart';
import 'mandelbrot.dart';
import 'newton.dart';
import 'snowflake.dart';

class _Chapter {
  const _Chapter(this.name, this.teaser, this.preview, this.open);
  final String name, teaser;
  final CustomPainter Function() preview;
  final Widget Function() open;
}

final List<_Chapter> _chapters = [
  _Chapter(
    'chaos game',
    'Pure luck draws a perfect pattern.',
    () => _DotsPreview(_chaosDots, Tone.gold),
    () => ChapterShell<ChaosModel>(
      create: ChaosModel.new,
      painter: ChaosPainter.new,
      title: 'chaos game',
      kicker: 'order from luck',
    ),
  ),
  _Chapter(
    'snowflake',
    'An edge of infinite length, folded into a coin.',
    () => _KochPreview(),
    () => ChapterShell<SnowflakeModel>(
      create: SnowflakeModel.new,
      painter: SnowflakePainter.new,
      title: 'snowflake',
      kicker: 'infinite edge',
    ),
  ),
  _Chapter(
    'mandelbrot',
    'One tiny rule. A map of endless worlds.',
    () => _DotsPreview(_mandelDots, Tone.teal),
    () => ChapterShell<MandelModel>(
      create: MandelModel.new,
      painter: MandelPainter.new,
      title: 'mandelbrot',
      kicker: 'the map of shapes',
    ),
  ),
  _Chapter(
    'newton',
    'Find where a curve hits zero. Get a fractal.',
    () => _DotsPreview(_newtonDots, Tone.rose),
    () => ChapterShell<NewtonModel>(
      create: NewtonModel.new,
      painter: NewtonPainter.new,
      title: 'newton',
      kicker: 'guesses that choose sides',
    ),
  ),
  _Chapter(
    'golden',
    'The spiral that never stops zooming.',
    () => _GoldenPreview(),
    () => const GoldenScreen(),
  ),
];

class Hub extends StatelessWidget {
  const Hub({super.key});

  void _open(BuildContext context, _Chapter c) {
    Navigator.of(context).push(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, __, ___) => c.open(),
      transitionsBuilder: (_, a, __, child) =>
          FadeTransition(opacity: a, child: child),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth;
          final cols = w > 980 ? 3 : (w > 560 ? 2 : 1);
          const gap = 18.0;
          final pad = w > 560 ? 40.0 : 22.0;
          final tileW = (w - pad * 2 - gap * (cols - 1)) / cols;
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(pad, 36, pad, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('fractals',
                    style: thin.copyWith(fontSize: 14, letterSpacing: 5)),
                const SizedBox(height: 8),
                Text(
                  'Five ways endless detail hides inside simple rules.\nTouch everything.',
                  style: thin.copyWith(
                      fontSize: 11.5, color: Tone.dim, height: 1.7),
                ),
                const SizedBox(height: 14),
                Container(width: 22, height: 0.6, color: Tone.line),
                const SizedBox(height: 30),
                Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (var i = 0; i < _chapters.length; i++)
                      SizedBox(
                        width: tileW,
                        child: _Tile(
                          index: i + 1,
                          chapter: _chapters[i],
                          onTap: () => _open(context, _chapters[i]),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

class _Tile extends StatefulWidget {
  const _Tile({required this.index, required this.chapter, required this.onTap});
  final int index;
  final _Chapter chapter;
  final VoidCallback onTap;

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.chapter;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: BoxDecoration(
            border: Border.all(
                color: _hover ? Tone.gold.withAlpha(0xA0) : Tone.line,
                width: 0.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1.45,
                child: RepaintBoundary(
                  child: CustomPaint(
                      painter: c.preview(), child: const SizedBox.expand()),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(widget.index.toString().padLeft(2, '0'),
                            style: thin.copyWith(
                                fontSize: 10, color: Tone.ghost)),
                        const SizedBox(width: 12),
                        Text(c.name,
                            style: thin.copyWith(
                                fontSize: 12, letterSpacing: 2.6)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(c.teaser,
                        style: thin.copyWith(
                            fontSize: 11, color: Tone.dim, height: 1.5)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── previews (all computed once, lazily) ───────────────────────────────────
// Each preview is a Float32List of unit-square points in [-1, 1], y down.

class _DotsPreview extends CustomPainter {
  _DotsPreview(this.pts, this.color);
  final Float32List pts;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide * 0.40;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(s);
    canvas.drawRawPoints(
        ui.PointMode.points,
        pts,
        Paint()
          ..strokeWidth = 1.1 / s
          ..color = color.withAlpha(0xC0));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DotsPreview old) => false;
}

/// Chaos game, 3 corners, halfway.
final Float32List _chaosDots = () {
  final rng = math.Random(7);
  final cs = [
    for (var i = 0; i < 3; i++)
      [math.cos(-math.pi / 2 + 2 * math.pi * i / 3),
       math.sin(-math.pi / 2 + 2 * math.pi * i / 3)]
  ];
  const n = 5000;
  final out = Float32List(n * 2);
  var x = 0.2, y = 0.1;
  for (var i = -10; i < n; i++) {
    final c = cs[rng.nextInt(3)];
    x = (x + c[0]) / 2;
    y = (y + c[1]) / 2;
    if (i >= 0) {
      out[i * 2] = x;
      out[i * 2 + 1] = y;
    }
  }
  return out;
}();

/// Contour lines of the Mandelbrot set: dots where the escape count changes.
final Float32List _mandelDots = () {
  const w = 150, h = 110, maxIt = 26;
  final label = List.filled(w * h, 0);
  for (var j = 0; j < h; j++) {
    for (var i = 0; i < w; i++) {
      final cx = -2.1 + 3.0 * i / w;
      final cy = -1.1 + 2.2 * j / h;
      var x = 0.0, y = 0.0, k = 0;
      while (k < maxIt && x * x + y * y <= 4) {
        final nx = x * x - y * y + cx;
        y = 2 * x * y + cy;
        x = nx;
        k++;
      }
      label[j * w + i] = k;
    }
  }
  return _contours(label, w, h, aspect: 3.0 / 2.2);
}();

/// Newton basins for z³ = 1: dots on the borders between the three colours.
final Float32List _newtonDots = () {
  const w = 170, h = 120;
  final label = List.filled(w * h, 0);
  for (var j = 0; j < h; j++) {
    for (var i = 0; i < w; i++) {
      var x = -1.7 + 3.4 * i / w, y = -1.2 + 2.4 * j / h;
      var which = 0;
      for (var k = 0; k < 30; k++) {
        // z ← z − (z³ − 1)/(3z²)
        final x2 = x * x - y * y, y2 = 2 * x * y; // z²
        final x3 = x2 * x - y2 * y - 1, y3 = x2 * y + y2 * x; // z³ − 1
        final dx = 3 * x2, dy = 3 * y2; // 3z²
        final d = dx * dx + dy * dy;
        if (d < 1e-12) break;
        x -= (x3 * dx + y3 * dy) / d;
        y -= (y3 * dx - x3 * dy) / d;
        if ((x - 1) * (x - 1) + y * y < 1e-6) {
          which = 1;
          break;
        }
        if ((x + 0.5) * (x + 0.5) + (y - 0.8660254) * (y - 0.8660254) < 1e-6) {
          which = 2;
          break;
        }
        if ((x + 0.5) * (x + 0.5) + (y + 0.8660254) * (y + 0.8660254) < 1e-6) {
          which = 3;
          break;
        }
      }
      label[j * w + i] = which;
    }
  }
  return _contours(label, w, h, aspect: 3.4 / 2.4);
}();

/// Points where a label differs from its right or lower neighbour, mapped to
/// [-1, 1] on the long side (the short side scaled by 1/aspect).
Float32List _contours(List<int> label, int w, int h, {required double aspect}) {
  final out = <double>[];
  for (var j = 0; j < h - 1; j++) {
    for (var i = 0; i < w - 1; i++) {
      final a = label[j * w + i];
      if (a != label[j * w + i + 1] || a != label[(j + 1) * w + i]) {
        out.add((i / w * 2 - 1));
        out.add((j / h * 2 - 1) / aspect);
      }
    }
  }
  return Float32List.fromList(out);
}

class _KochPreview extends CustomPainter {
  final Float32List pts = kochPoints(4);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide * 0.40;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2 + s * 0.06);
    canvas.scale(s);
    canvas.drawRawPoints(
        ui.PointMode.polygon,
        pts,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9 / s
          ..strokeJoin = StrokeJoin.round
          ..color = Tone.gold);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_KochPreview old) => false;
}

class _GoldenPreview extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final phi = (1 + math.sqrt(5)) / 2;
    final unit = size.shortestSide * 0.50;
    // the fixed point of the spiral similarity, as in the chapter itself
    final den = 1 + 1 / (phi * phi);
    final pX = phi / den, pY = 1 / den;
    final o = size.center(Offset.zero);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6
      ..color = Tone.line;
    final spiral = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round
      ..color = Tone.gold;
    for (var j = 0; j < 12; j++) {
      final sc = math.pow(phi, -j).toDouble();
      final rot = math.pi / 2 * j;
      final cr = math.cos(rot) * sc, sr = math.sin(rot) * sc;
      Offset map(double wx, double wy) {
        final dx = wx - pX, dy = wy - pY;
        return Offset(o.dx + (dx * cr - dy * sr) * unit,
            o.dy + (dx * sr + dy * cr) * unit);
      }

      final a = map(0, 0), b = map(1, 0), c = map(1, 1), d = map(0, 1);
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(c.dx, c.dy)
        ..lineTo(d.dx, d.dy)
        ..close();
      canvas.drawPath(path, edge);
      canvas.drawArc(Rect.fromCircle(center: c, radius: sc * unit),
          math.pi + rot, math.pi / 2, false, spiral);
    }
  }

  @override
  bool shouldRepaint(_GoldenPreview old) => false;
}
