// φ (golden): the golden ratio and a golden fractal.
//
//  ◻  SPIRAL: A golden rectangle minus a square is a smaller golden
//     rectangle turned 90°. The whole picture is invariant under one spiral
//     similarity  T(z) = (i/φ)·z + φ, so the zoom never ends.
//
//  ○  JULIA: c = λ/2 − λ²/4, λ = e^(2πi/φ). Near the fixed point z* = λ/2
//     orbits turn by the golden angle each step, filling invariant rings.
//
// Gestures: pinch / scroll = zoom · drag = pan · double-tap = reset
//           tap (Julia) = drop an orbit

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'common.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  Model
// ═══════════════════════════════════════════════════════════════════════════

enum Scene { spiral, julia }

class GoldenModel extends ChangeNotifier {
  GoldenModel() {
    ui.FragmentProgram.fromAsset('shaders/siegel.frag').then((program) {
      if (_disposed) return;
      shader = program.fragmentShader();
    }, onError: (Object e) {
      shaderError = '$e';
    });
    _computeOrbits();
  }

  // ── constants ────────────────────────────────────────────────────────────
  static final double phi = (1 + math.sqrt(5)) / 2;
  static final double lnPhi = math.log(phi);

  // spiral similarity T(z) = (i/φ)z + φ → fixed point P = φ / (1 − i/φ)
  static final double _den = 1 + 1 / (phi * phi);
  static final double px = phi / _den, py = 1 / _den;

  // golden Julia set
  static final double _turn = 2 * math.pi / phi;
  static final double lx = math.cos(_turn), ly = math.sin(_turn); // λ
  static final double cx = lx / 2 - (lx * lx - ly * ly) / 4;
  static final double cy = ly / 2 - (2 * lx * ly) / 4;
  static final double zx = lx / 2, zy = ly / 2; // z*

  static const homeSpan = 3.0;
  static const diskSpan = 0.95;

  // ── state ────────────────────────────────────────────────────────────────
  final Ping hud = Ping(); // ~8 Hz, for text overlays only
  Size size = Size.zero;
  double time = 0;
  Scene scene = Scene.spiral;
  double switchedAt = 0;
  double fps = 60;

  ui.FragmentShader? shader;
  String? shaderError;
  bool _disposed = false;

  // spiral
  double depth = 0;
  Offset pan = Offset.zero;
  double _lastTouch = -10;

  // julia camera
  double camX = 0, camY = 0, span = homeSpan;
  double? _tX, _tY, _tSpan;

  double get iterations =>
      (170 + 70 * (math.log(homeSpan / span) / math.ln2))
          .clamp(170.0, 540.0)
          .toDouble();

  // orbits
  static const seeds = 12;
  static const maxIter = 1600;
  static const walkerSeed = 3;
  final List<Float32List> orbitWorld =
      List.generate(seeds, (_) => Float32List(maxIter * 2));
  final List<Float32List> orbitScreen =
      List.generate(seeds, (_) => Float32List(maxIter * 2));
  final Int32List orbitCount = Int32List(seeds);
  double avgTurnDeg = 0;

  static const userSlots = 8;
  final List<Float32List> userWorld =
      List.generate(userSlots, (_) => Float32List(maxIter * 2));
  final List<Float32List> userScreen =
      List.generate(userSlots, (_) => Float32List(maxIter * 2));
  final Int32List userCount = Int32List(userSlots);
  int _nextUser = 0;
  String userNote = '';

  int get reveal => ((time - switchedAt) * 320).floor();

  // ── orbits ───────────────────────────────────────────────────────────────
  static int _iterate(double x, double y, Float32List out) {
    var n = 0;
    for (var i = 0; i < maxIter; i++) {
      final nx = x * x - y * y + cx;
      y = 2 * x * y + cy;
      x = nx;
      if (x * x + y * y > 4) break;
      out[n * 2] = x;
      out[n * 2 + 1] = y;
      n++;
    }
    return n;
  }

  void _computeOrbits() {
    const dir = 0.7;
    for (var i = 0; i < seeds; i++) {
      final r = 0.025 + i * 0.028;
      orbitCount[i] = _iterate(
          zx + r * math.cos(dir), zy + r * math.sin(dir), orbitWorld[i]);
    }
    // measured rotation number around z*: average wrapped turn per step
    final o = orbitWorld[walkerSeed];
    final n = orbitCount[walkerSeed];
    var sum = 0.0;
    for (var k = 1; k < n; k++) {
      final a0 = math.atan2(o[k * 2 - 1] - zy, o[k * 2 - 2] - zx);
      final a1 = math.atan2(o[k * 2 + 1] - zy, o[k * 2] - zx);
      var d = a1 - a0;
      while (d > math.pi) {
        d -= 2 * math.pi;
      }
      while (d <= -math.pi) {
        d += 2 * math.pi;
      }
      sum += d;
    }
    if (n > 1) avgTurnDeg = sum / (n - 1) * 180 / math.pi;
  }

  double get _scale => size.shortestSide / span;

  Offset worldToScreen(double x, double y) {
    final s = _scale;
    return Offset(
        size.width / 2 + (x - camX) * s, size.height / 2 + (y - camY) * s);
  }

  Offset screenToWorld(Offset p) {
    final s = _scale;
    return Offset(camX + (p.dx - size.width / 2) / s,
        camY + (p.dy - size.height / 2) / s);
  }

  void _project() {
    final s = _scale;
    final ox = size.width / 2 - camX * s, oy = size.height / 2 - camY * s;
    final rv = reveal;
    void proj(Float32List w, Float32List out, int n) {
      for (var k = 0; k < n * 2; k += 2) {
        out[k] = ox + w[k] * s;
        out[k + 1] = oy + w[k + 1] * s;
      }
    }

    for (var i = 0; i < seeds; i++) {
      proj(orbitWorld[i], orbitScreen[i], math.min(orbitCount[i], rv));
    }
    for (var i = 0; i < userSlots; i++) {
      proj(userWorld[i], userScreen[i], userCount[i]);
    }
  }

  // ── frame ────────────────────────────────────────────────────────────────
  double _hudClock = 0;

  void tick(double dt) {
    time += dt;
    if (dt > 0) fps = fps * 0.94 + (1 / dt) * 0.06;

    if (scene == Scene.spiral) {
      if (time - _lastTouch > 2.5) depth += dt * 0.22; // drift when idle
    } else {
      final tS = _tSpan;
      if (tS != null) {
        final k = 1 - math.pow(0.015, dt).toDouble();
        span = math.exp(math.log(span) + (math.log(tS) - math.log(span)) * k);
        camX += (_tX! - camX) * k;
        camY += (_tY! - camY) * k;
        if ((math.log(span / tS)).abs() < 0.002) _tSpan = null;
      }
      _project();
    }

    _hudClock += dt;
    if (_hudClock > 0.12) {
      _hudClock = 0;
      hud.ping();
    }
    notifyListeners();
  }

  // ── interaction ──────────────────────────────────────────────────────────
  double _lastScale = 1;

  void setScene(Scene s) {
    if (s == scene) return;
    scene = s;
    switchedAt = time;
    hud.ping();
  }

  void scaleStart() {
    _lastScale = 1;
    _lastTouch = time;
    _tSpan = null;
  }

  void scaleUpdate(Offset focal, Offset delta, double scale) {
    _lastTouch = time;
    final f = scale / _lastScale;
    _lastScale = scale;
    if (scene == Scene.spiral) {
      depth += math.log(f) / lnPhi;
      pan += delta;
    } else {
      _zoomAt(focal, f);
      final s = _scale;
      camX -= delta.dx / s;
      camY -= delta.dy / s;
    }
  }

  void _zoomAt(Offset focal, double f) {
    final w = screenToWorld(focal);
    span = (span / f).clamp(1e-4, 8.0).toDouble();
    final s = _scale;
    camX = w.dx - (focal.dx - size.width / 2) / s;
    camY = w.dy - (focal.dy - size.height / 2) / s;
  }

  void wheel(Offset at, double dy) {
    _lastTouch = time;
    final f = math.exp(-dy * 0.0015);
    if (scene == Scene.spiral) {
      depth += math.log(f) / lnPhi;
    } else {
      _tSpan = null;
      _zoomAt(at, f);
    }
  }

  void tap(Offset p) {
    if (scene != Scene.julia) return;
    final w = screenToWorld(p);
    final slot = _nextUser;
    _nextUser = (_nextUser + 1) % userSlots;
    userCount[slot] = _iterate(w.dx, w.dy, userWorld[slot]);
    userNote = userCount[slot] < maxIter
        ? 'escaped after ${userCount[slot]} steps'
        : 'bounded · it keeps circling';
    hud.ping();
  }

  void doubleTap() {
    _lastTouch = time;
    if (scene == Scene.spiral) {
      pan = Offset.zero;
      return;
    }
    final wide = span > (homeSpan + diskSpan) / 2;
    _tX = wide ? zx : 0;
    _tY = wide ? zy : 0;
    _tSpan = wide ? diskSpan : homeSpan;
  }

  // ── text for the overlays ────────────────────────────────────────────────
  static String _fib(int n) {
    var a = BigInt.one, b = BigInt.one;
    for (var i = 2; i < n; i++) {
      final c = a + b;
      a = b;
      b = c;
    }
    return '$b / $a = ${(b / a).toStringAsFixed(9)}';
  }

  static String fmtC(double x, double y) =>
      '${x.toStringAsFixed(4)} ${y >= 0 ? '+' : '−'} '
      '${y.abs().toStringAsFixed(4)}i';

  String get zoomText {
    if (scene == Scene.spiral) return 'φ^${depth.toStringAsFixed(1)}';
    final z = homeSpan / span;
    return z < 10 ? '×${z.toStringAsFixed(1)}' : '×${z.round()}';
  }

  String get caption {
    if (scene == Scene.spiral) {
      final n = 2 + depth.floor().abs() % 28;
      return 'Cut a square off a golden rectangle and what is left is a smaller golden rectangle. Forever.\nF${n + 1} / F$n  →  φ        ${_fib(n + 1)}';
    }
    if (shaderError != null) return 'shader error: $shaderError';
    return 'Tap to drop a dot. It hops around the centre by the golden angle, never landing twice.\nturn per step  ${avgTurnDeg.toStringAsFixed(2)}°   ·   '
        'golden angle  137.51°'
        '${userNote.isEmpty ? '' : '\n$userNote'}';
  }

  List<String> get formula => scene == Scene.spiral
      ? const [
          'φ = 1 + 1/φ = (1 + √5) / 2',
          'T(z) = (i/φ)·z + φ',
          'zoom ×φ, turn 90°  →  the same picture',
        ]
      : [
          'z ↦ z² + c',
          'c = λ/2 − λ²/4,  λ = e^(2πi/φ)',
          'c = ${fmtC(cx, cy)}',
          'near z* = λ/2, orbits turn 1/φ of a turn',
        ];

  List<String> get gestures => scene == Scene.spiral
      ? const ['pinch · scroll   zoom', 'drag   pan', 'double-tap   recentre']
      : const [
          'pinch · scroll   zoom',
          'drag   pan',
          'tap   drop an orbit',
          'double-tap   disk ↔ whole set',
        ];

  @override
  void dispose() {
    _disposed = true;
    shader?.dispose();
    hud.dispose();
    super.dispose();
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  Screen
// ═══════════════════════════════════════════════════════════════════════════

class GoldenScreen extends StatefulWidget {
  const GoldenScreen({super.key});

  @override
  State<GoldenScreen> createState() => _GoldenScreenState();
}

class _GoldenScreenState extends State<GoldenScreen>
    with SingleTickerProviderStateMixin {
  final GoldenModel _m = GoldenModel();
  late final GoldenPainter _painter = GoldenPainter(_m);
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;
  bool _info = false;

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  void _onTick(Duration elapsed) {
    final dt = math.min((elapsed - _last).inMicroseconds / 1e6, 0.05);
    _last = elapsed;
    _m.tick(dt);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _m.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          // ── the view: full bleed ─────────────────────────────────────────
          Listener(
            onPointerSignal: (e) {
              if (e is PointerScrollEvent) {
                _m.wheel(e.localPosition, e.scrollDelta.dy);
              }
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onScaleStart: (_) => _m.scaleStart(),
              onScaleUpdate: (d) =>
                  _m.scaleUpdate(d.localFocalPoint, d.focalPointDelta, d.scale),
              onTapUp: (d) => _m.tap(d.localPosition),
              onDoubleTap: _m.doubleTap,
              child: LayoutBuilder(builder: (context, c) {
                _m.size = c.biggest;
                return RepaintBoundary(
                  child: CustomPaint(
                    painter: _painter,
                    isComplex: true,
                    willChange: true,
                    child: const SizedBox.expand(),
                  ),
                );
              }),
            ),
          ),

          // ── overlays: thin, quiet, out of the way ───────────────────────
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
              child: ListenableBuilder(
                listenable: _m.hud,
                builder: (context, _) => Stack(
                  children: [
                    Align(
                      alignment: Alignment.topLeft,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GlyphButton(
                            shape: GlyphShape.back,
                            size: 30,
                            onTap: () => Navigator.of(context).maybePop(),
                          ),
                          const SizedBox(height: 6),
                          _TitleBlock(model: _m),
                        ],
                      ),
                    ),
                    Align(
                      alignment: Alignment.topRight,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _Glyph(
                            size: 26,
                            selected: _info,
                            shape: _Shape.info,
                            onTap: () => setState(() => _info = !_info),
                          ),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            child: _info
                                ? Padding(
                                    padding: const EdgeInsets.only(top: 12),
                                    child: _InfoPanel(model: _m),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: _BottomBar(model: _m),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TitleBlock extends StatelessWidget {
  const _TitleBlock({required this.model});
  final GoldenModel model;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('φ  golden',
              style: thin.copyWith(fontSize: 12, letterSpacing: 3.2)),
          Text(model.scene == Scene.spiral ? 'spiral' : 'julia',
              style: thin.copyWith(
                  fontSize: 10, letterSpacing: 2.4, color: Tone.ghost)),
          const SizedBox(height: 10),
          Container(width: 18, height: 0.6, color: Tone.line),
          const SizedBox(height: 8),
          Text(model.zoomText,
              style: thin.copyWith(fontSize: 10, color: Tone.dim)),
        ],
      ),
    );
  }
}

class _InfoPanel extends StatelessWidget {
  const _InfoPanel({required this.model});
  final GoldenModel model;

  @override
  Widget build(BuildContext context) {
    final small = thin.copyWith(fontSize: 10, color: Tone.dim);
    return Container(
      width: 250,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: const Color(0xCC070709),
        border: Border.all(color: Tone.line, width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final l in model.formula)
            Text(l, style: thin.copyWith(fontStyle: FontStyle.italic)),
          const SizedBox(height: 10),
          Container(height: 0.5, color: Tone.line),
          const SizedBox(height: 10),
          for (final g in model.gestures) Text(g, style: small),
          const SizedBox(height: 10),
          Text('${model.fps.round()} fps', style: small.copyWith(color: Tone.ghost)),
        ],
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.model});
  final GoldenModel model;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IgnorePointer(
          child: Text(
            model.caption,
            textAlign: TextAlign.center,
            style: thin.copyWith(fontSize: 10, color: Tone.dim),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Glyph(
              shape: _Shape.square,
              selected: model.scene == Scene.spiral,
              onTap: () => model.setScene(Scene.spiral),
            ),
            const SizedBox(width: 18),
            Container(width: 0.5, height: 14, color: Tone.line),
            const SizedBox(width: 18),
            _Glyph(
              shape: _Shape.circle,
              selected: model.scene == Scene.julia,
              onTap: () => model.setScene(Scene.julia),
            ),
          ],
        ),
      ],
    );
  }
}

// ── Geometric glyph buttons ────────────────────────────────────────────────

enum _Shape { square, circle, info }

class _Glyph extends StatelessWidget {
  const _Glyph({
    required this.shape,
    required this.selected,
    required this.onTap,
    this.size = 34,
  });

  final _Shape shape;
  final bool selected;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _GlyphPainter(shape, selected)),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.shape, this.selected);
  final _Shape shape;
  final bool selected;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..color = selected ? Tone.gold : Tone.ghost;
    switch (shape) {
      case _Shape.square:
        // a golden rectangle split into its square + the next one
        final r = Rect.fromCenter(center: c, width: 18, height: 18 / GoldenModel.phi);
        canvas.drawRect(r, p);
        canvas.drawLine(Offset(r.left + r.height, r.top),
            Offset(r.left + r.height, r.bottom), p);
        canvas.drawArc(
            Rect.fromCircle(center: Offset(r.left + r.height, r.bottom), radius: r.height),
            math.pi, math.pi / 2, false, p);
      case _Shape.circle:
        canvas.drawCircle(c, 8, p);
        canvas.drawCircle(c, 3.2, p);
        canvas.drawCircle(c + const Offset(5.4, -2.8), 1.1,
            Paint()..color = p.color);
      case _Shape.info:
        canvas.drawCircle(c, size.width / 2 - 1, p..strokeWidth = 0.7);
        canvas.drawLine(c + const Offset(0, -1), c + const Offset(0, 5), p);
        canvas.drawCircle(c + const Offset(0, -4.2), 0.8, Paint()..color = p.color);
    }
    if (selected && shape != _Shape.info) {
      canvas.drawCircle(Offset(c.dx, size.height - 1.5), 1.2,
          Paint()..color = Tone.gold);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.selected != selected || old.shape != shape;
}

// ═══════════════════════════════════════════════════════════════════════════
//  Painter
// ═══════════════════════════════════════════════════════════════════════════

class GoldenPainter extends CustomPainter {
  GoldenPainter(this.m) : super(repaint: m);
  final GoldenModel m;

  final Paint _bg = Paint()..color = Tone.bg;
  final Path _sq = Path();
  final Paint _edge = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.6
    ..color = Tone.line;
  final Paint _diag = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.5
    ..color = Tone.faint;
  final Paint _spiral = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.1
    ..strokeCap = StrokeCap.round
    ..color = Tone.gold;
  final Paint _shader = Paint();
  final Paint _orbit = Paint()
    ..strokeWidth = 1.1
    ..strokeCap = StrokeCap.round;
  final Paint _user = Paint()
    ..strokeWidth = 1.3
    ..strokeCap = StrokeCap.round
    ..color = const Color(0xE6FFFFFF);
  final Paint _ring = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.8;
  final Paint _ray = Paint()..strokeWidth = 0.7;
  final Paint _dot = Paint();
  final Paint _fade = Paint();

  // tiny label cache: "1/φ⁷" etc. are laid out once and reused
  final Map<int, TextPainter> _labels = {};
  static const _sup = '⁰¹²³⁴⁵⁶⁷⁸⁹';

  TextPainter _label(int k) {
    final cached = _labels[k];
    if (cached != null) return cached;
    if (_labels.length > 80) _labels.clear();
    final digits = k.abs().toString().split('').map((d) => _sup[int.parse(d)]).join();
    final text = k == 0 ? '1' : (k > 0 ? '1/φ$digits' : 'φ$digits');
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
            color: Tone.dim, fontSize: 10, fontWeight: FontWeight.w300,
            fontStyle: FontStyle.italic, letterSpacing: 0.4),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    return _labels[k] = tp;
  }

  @override
  void paint(Canvas canvas, Size size) {
    m.size = size;
    if (m.scene == Scene.spiral) {
      _paintSpiral(canvas, size);
    } else {
      _paintJulia(canvas, size);
    }
    // soft fade on scene change
    final f = 1 - ((m.time - m.switchedAt) / 0.5).clamp(0.0, 1.0);
    if (f > 0) {
      _fade.color = Tone.bg.withAlpha((f * 255).round());
      canvas.drawRect(Offset.zero & size, _fade);
    }
  }

  // ── ◻ spiral ─────────────────────────────────────────────────────────────
  void _paintSpiral(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, _bg);
    final phi = GoldenModel.phi;
    final unit = size.shortestSide * 0.5; // px per world unit at e = 0
    final o = size.center(Offset.zero) + m.pan;
    final base = m.depth.floor();
    final frac = m.depth - base;
    final pX = GoldenModel.px, pY = GoldenModel.py;

    for (var j = -7; j <= 20; j++) {
      final e = j - frac;
      final sc = math.pow(phi, -e).toDouble();
      final side = sc * unit;
      if (side < 0.8) break;
      if (side > size.longestSide * 5) continue;
      final rot = math.pi / 2 * e;
      final cr = math.cos(rot) * sc, sr = math.sin(rot) * sc;

      // world → screen through Tᵉ: P + aᵉ(w − P), then into pixels
      Offset map(double wx, double wy) {
        final dx = wx - pX, dy = wy - pY;
        return Offset(o.dx + (dx * cr - dy * sr) * unit,
            o.dy + (dx * sr + dy * cr) * unit);
      }

      final a = map(0, 0), b = map(1, 0), c = map(1, 1), d = map(0, 1);
      _sq
        ..reset()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(c.dx, c.dy)
        ..lineTo(d.dx, d.dy)
        ..close();
      canvas.drawPath(_sq, _edge);
      // the square's diagonal: a quiet construction line
      canvas.drawLine(a, c, _diag);

      // golden spiral: quarter circle centred at (1,1), radius 1, from π
      canvas.drawArc(Rect.fromCircle(center: c, radius: side), math.pi + rot,
          math.pi / 2, false, _spiral);

      if (side > 96 && side < size.longestSide * 1.4) {
        final tp = _label(j + base);
        final mid = Offset.lerp(a, c, 0.5)!;
        tp.paint(canvas, mid - Offset(tp.width / 2, tp.height / 2));
      }
    }

    // P: the eye of the spiral, the fixed point of T
    _ring.color = Tone.text;
    canvas.drawCircle(o, 2.6, _ring);
  }

  // ── ○ julia ──────────────────────────────────────────────────────────────
  void _paintJulia(Canvas canvas, Size size) {
    final shader = m.shader;
    if (shader != null) {
      shader
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, GoldenModel.cx)
        ..setFloat(3, GoldenModel.cy)
        ..setFloat(4, m.camX)
        ..setFloat(5, m.camY)
        ..setFloat(6, m.span)
        ..setFloat(7, m.time)
        ..setFloat(8, m.iterations);
      _shader.shader = shader;
      canvas.drawRect(Offset.zero & size, _shader);
    } else {
      canvas.drawRect(Offset.zero & size, _bg);
    }

    // invariant rings of the Siegel disk
    final rv = m.reveal;
    for (var i = 0; i < GoldenModel.seeds; i++) {
      final n = math.min(m.orbitCount[i], rv);
      if (n <= 0) continue;
      final t = i / (GoldenModel.seeds - 1);
      _orbit.color =
          Color.lerp(const Color(0xFF8FE3DA), const Color(0xFFF3E3B8), t)!
              .withAlpha(0xB0);
      canvas.drawRawPoints(ui.PointMode.points,
          Float32List.sublistView(m.orbitScreen[i], 0, n * 2), _orbit);
    }

    // your orbits
    for (var i = 0; i < GoldenModel.userSlots; i++) {
      final n = m.userCount[i];
      if (n == 0) continue;
      canvas.drawRawPoints(ui.PointMode.points,
          Float32List.sublistView(m.userScreen[i], 0, n * 2), _user);
    }

    // the walker: hops around z* by (on average) the golden angle
    final zs = m.worldToScreen(GoldenModel.zx, GoldenModel.zy);
    final wn = math.min(m.orbitCount[GoldenModel.walkerSeed], rv);
    if (wn > 2) {
      final k = ((m.time - m.switchedAt) * 1.4).floor() % (wn - 1) + 1;
      final w = m.orbitScreen[GoldenModel.walkerSeed];
      final p0 = Offset(w[k * 2 - 2], w[k * 2 - 1]);
      final p1 = Offset(w[k * 2], w[k * 2 + 1]);
      _ray.color = Tone.rose.withAlpha(0x70);
      canvas.drawLine(zs, p0, _ray);
      _ray.color = Tone.rose;
      canvas.drawLine(zs, p1, _ray);
      _ring.color = Tone.rose.withAlpha(0x90);
      canvas.drawCircle(p0, 2.4, _ring);
      _dot.color = Tone.rose;
      canvas.drawCircle(p1, 2.6, _dot);
    }
    _ring.color = Tone.text;
    canvas.drawCircle(zs, 2.6, _ring);
  }

  @override
  bool shouldRepaint(GoldenPainter old) => old.m != m;
}
