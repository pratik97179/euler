// Shared pieces for every chapter: palette, camera, the chapter model base
// class, and ChapterShell (gestures, story card, sliders, formula panel).
//
// A chapter is three small things:
//   • a ChapterModel   – state + interaction (grab / drag / tap / zoom)
//   • a CustomPainter  – repaints from the model (no widget rebuilds per frame)
//   • a list of story steps in plain language
// ChapterShell does the rest.

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

// ── Visual language ────────────────────────────────────────────────────────

class Tone {
  static const bg = Color(0xFF070709);
  static const line = Color(0x40FFFFFF); // hairlines
  static const faint = Color(0x24FFFFFF);
  static const text = Color(0xCCFFFFFF);
  static const dim = Color(0x80FFFFFF);
  static const ghost = Color(0x4DFFFFFF);
  static const gold = Color(0xFFE6C47A);
  static const rose = Color(0xFFE88AA6);
  static const teal = Color(0xFF8FE3DA);
  static const lav = Color(0xFFB9A6F0);
  static const sage = Color(0xFFA8D5A0);
  static const peach = Color(0xFFF0A878);

  /// Same order as the Newton shader's root colours.
  static const palette = [gold, rose, teal, lav, sage, peach];
}

const thin = TextStyle(
  color: Tone.text,
  fontSize: 11,
  fontWeight: FontWeight.w300,
  letterSpacing: 0.6,
  height: 1.5,
  fontFeatures: [FontFeature.tabularFigures()],
);

class Ping extends ChangeNotifier {
  void ping() => notifyListeners();
}

String fmtC(double x, double y) =>
    '${x.toStringAsFixed(3)} ${y >= 0 ? '+' : '−'} ${y.abs().toStringAsFixed(3)}i';

// ── Camera: world ↔ screen, smooth fly-to ──────────────────────────────────

class Camera {
  Camera({
    this.cx = 0,
    this.cy = 0,
    this.span = 3,
    this.minSpan = 1e-4,
    this.maxSpan = 8,
  });

  double cx, cy, span; // span = world units across the shorter canvas side
  final double minSpan, maxSpan;
  Size size = Size.zero;
  double? _tx, _ty, _ts;

  double get scale => size.isEmpty ? 1 : size.shortestSide / span;

  Offset toScreen(double x, double y) {
    final s = scale;
    return Offset(
        size.width / 2 + (x - cx) * s, size.height / 2 + (y - cy) * s);
  }

  Offset toWorld(Offset p) {
    final s = scale;
    return Offset(cx + (p.dx - size.width / 2) / s,
        cy + (p.dy - size.height / 2) / s);
  }

  void zoomAt(Offset focal, double f) {
    _ts = null;
    final w = toWorld(focal);
    span = (span / f).clamp(minSpan, maxSpan).toDouble();
    final s = scale;
    cx = w.dx - (focal.dx - size.width / 2) / s;
    cy = w.dy - (focal.dy - size.height / 2) / s;
  }

  void panPx(Offset d) {
    _ts = null;
    final s = scale;
    cx -= d.dx / s;
    cy -= d.dy / s;
  }

  void flyTo(double x, double y, double s) {
    _tx = x;
    _ty = y;
    _ts = s;
  }

  void update(double dt) {
    final ts = _ts;
    if (ts == null) return;
    final k = 1 - math.pow(0.02, dt).toDouble();
    span = math.exp(math.log(span) + (math.log(ts) - math.log(span)) * k);
    cx += (_tx! - cx) * k;
    cy += (_ty! - cy) * k;
    if (math.log(span / ts).abs() < 0.002 &&
        (cx - _tx!).abs() < span * 0.002 &&
        (cy - _ty!).abs() < span * 0.002) {
      _ts = null;
    }
  }
}

// ── Chapter model base ─────────────────────────────────────────────────────

class Control {
  Control(
    this.label,
    this.value,
    this.min,
    this.max,
    this.set, {
    this.fmt,
    this.divisions = 0,
  });

  final String label;
  final double Function() value;
  final double min, max;
  final void Function(double) set;
  final String Function(double)? fmt;
  final int divisions;

  String text() {
    final f = fmt;
    return f != null ? f(value()) : value().toStringAsFixed(2);
  }
}

abstract class ChapterModel extends ChangeNotifier {
  final Ping hud = Ping(); // ~8 Hz, text overlays only
  double time = 0;
  double fps = 60;
  int step = 0;
  double _hudClock = 0;
  bool _disposed = false;
  bool get disposed => _disposed;

  Size _size = Size.zero;
  Size get size => _size;
  set size(Size s) {
    if (s == _size) return;
    _size = s;
    onSize(s);
  }

  void onSize(Size s) {}

  // what each chapter provides
  List<String> get steps;
  List<String> get formula;
  String get caption => '';
  List<Control> get controls => const [];
  List<String> get gestures =>
      const ['pinch · scroll   zoom', 'drag   move', 'double-tap   reset view'];

  void onStep(int i) {}
  void tick(double dt) {}
  bool grab(Offset p) => false; // pointer down: true if a handle was caught
  void drag(Offset p, Offset delta) {} // only after grab() returned true
  void release() {}
  void pan(Offset delta) {}
  void zoom(Offset focal, double factor) {}
  void tap(Offset p) {}
  void doubleTap() {}

  // shared plumbing
  void goStep(int i) {
    step = math.max(0, math.min(i, steps.length - 1));
    onStep(step);
    hud.ping();
  }

  void frame(double dt) {
    time += dt;
    if (dt > 0) fps = fps * 0.94 + (1 / dt) * 0.06;
    tick(dt);
    _hudClock += dt;
    if (_hudClock > 0.12) {
      _hudClock = 0;
      hud.ping();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    hud.dispose();
    super.dispose();
  }
}

// ── Geometric glyph buttons ────────────────────────────────────────────────

enum GlyphShape { back, prev, next, info }

class GlyphButton extends StatelessWidget {
  const GlyphButton({
    super.key,
    required this.shape,
    required this.onTap,
    this.selected = false,
    this.enabled = true,
    this.size = 34,
  });

  final GlyphShape shape;
  final VoidCallback onTap;
  final bool selected, enabled;
  final double size;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _GlyphPainter(shape, selected, enabled)),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.shape, this.selected, this.enabled);
  final GlyphShape shape;
  final bool selected, enabled;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final col = !enabled
        ? Tone.faint
        : selected
            ? Tone.gold
            : Tone.dim;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = col;
    switch (shape) {
      case GlyphShape.back:
      case GlyphShape.prev:
        final h = shape == GlyphShape.back ? 6.0 : 4.5;
        final path = Path()
          ..moveTo(c.dx + h * 0.5, c.dy - h)
          ..lineTo(c.dx - h * 0.5, c.dy)
          ..lineTo(c.dx + h * 0.5, c.dy + h);
        canvas.drawPath(path, p);
      case GlyphShape.next:
        const hn = 4.5;
        final pathN = Path()
          ..moveTo(c.dx - hn * 0.5, c.dy - hn)
          ..lineTo(c.dx + hn * 0.5, c.dy)
          ..lineTo(c.dx - hn * 0.5, c.dy + hn);
        canvas.drawPath(pathN, p);
      case GlyphShape.info:
        canvas.drawCircle(c, size.width / 2 - 1, p..strokeWidth = 0.7);
        canvas.drawLine(c + const Offset(0, -1), c + const Offset(0, 5), p);
        canvas.drawCircle(c + const Offset(0, -4.2), 0.8,
            Paint()..color = p.color);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.shape != shape || old.selected != selected || old.enabled != enabled;
}

// ── Thin slider ────────────────────────────────────────────────────────────

class ThinSlider extends StatelessWidget {
  const ThinSlider({super.key, required this.control, required this.onChanged});
  final Control control;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final c = control;
    final t = ((c.value() - c.min) / (c.max - c.min)).clamp(0.0, 1.0).toDouble();
    final small = thin.copyWith(fontSize: 10, color: Tone.dim);
    return SizedBox(
      width: 200,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(c.label, style: small),
              Text(c.text(), style: small.copyWith(color: Tone.text)),
            ],
          ),
          LayoutBuilder(builder: (context, box) {
            void setAt(double dx) {
              final f = (dx / box.maxWidth).clamp(0.0, 1.0).toDouble();
              var v = c.min + f * (c.max - c.min);
              if (c.divisions > 0) {
                v = c.min + (f * c.divisions).round() / c.divisions * (c.max - c.min);
              }
              c.set(v);
              onChanged();
            }

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => setAt(d.localPosition.dx),
              onHorizontalDragStart: (d) => setAt(d.localPosition.dx),
              onHorizontalDragUpdate: (d) => setAt(d.localPosition.dx),
              child: SizedBox(
                height: 22,
                width: double.infinity,
                child: CustomPaint(painter: _SliderPainter(t, c.divisions)),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _SliderPainter extends CustomPainter {
  _SliderPainter(this.t, this.divisions);
  final double t;
  final int divisions;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final line = Paint()
      ..strokeWidth = 0.6
      ..color = Tone.line;
    canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    if (divisions > 0) {
      for (var i = 0; i <= divisions; i++) {
        final x = size.width * i / divisions;
        canvas.drawLine(Offset(x, y - 3), Offset(x, y + 3), line);
      }
    }
    final x = size.width * t;
    canvas.drawLine(Offset(0, y), Offset(x, y),
        Paint()..strokeWidth = 0.9..color = Tone.gold);
    canvas.drawCircle(Offset(x, y), 4.5, Paint()..color = Tone.bg);
    canvas.drawCircle(
        Offset(x, y),
        4.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9
          ..color = Tone.gold);
  }

  @override
  bool shouldRepaint(_SliderPainter old) =>
      old.t != t || old.divisions != divisions;
}

// ── The shell: canvas + gestures + quiet overlays ──────────────────────────

class ChapterShell<M extends ChapterModel> extends StatefulWidget {
  const ChapterShell({
    super.key,
    required this.create,
    required this.painter,
    required this.title,
    required this.kicker,
  });

  final M Function() create;
  final CustomPainter Function(M model) painter;
  final String title, kicker;

  @override
  State<ChapterShell<M>> createState() => _ChapterShellState<M>();
}

class _ChapterShellState<M extends ChapterModel> extends State<ChapterShell<M>>
    with SingleTickerProviderStateMixin {
  late final M _m = widget.create();
  late final CustomPainter _painter = widget.painter(_m);
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;
  bool _info = false;

  // pointer bookkeeping (one finger = drag / tap, two = pinch)
  final Map<int, Offset> _ptr = {};
  bool _grabbed = false, _moved = false;
  Offset _downPos = Offset.zero;
  double _downTime = 0;
  double _lastTapTime = -10;
  Offset _lastTapPos = Offset.zero;
  double _pinchDist = 0;
  Offset _pinchFocal = Offset.zero;

  @override
  void initState() {
    super.initState();
    _m.goStep(0);
    _ticker.start();
  }

  void _onTick(Duration elapsed) {
    final dt = math.min((elapsed - _last).inMicroseconds / 1e6, 0.05);
    _last = elapsed;
    _m.frame(dt);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _m.dispose();
    super.dispose();
  }

  // pointers
  void _down(PointerDownEvent e) {
    _ptr[e.pointer] = e.localPosition;
    if (_ptr.length == 1) {
      _downPos = e.localPosition;
      _downTime = _m.time;
      _moved = false;
      _grabbed = _m.grab(e.localPosition);
    } else if (_ptr.length == 2) {
      if (_grabbed) {
        _m.release();
        _grabbed = false;
      }
      _moved = true;
      _rebasePinch();
    }
  }

  void _rebasePinch() {
    final v = _ptr.values.take(2).toList();
    if (v.length < 2) return;
    _pinchDist = (v[0] - v[1]).distance;
    _pinchFocal = (v[0] + v[1]) / 2;
  }

  void _move(PointerMoveEvent e) {
    final old = _ptr[e.pointer];
    if (old == null) return;
    final pos = e.localPosition;
    _ptr[e.pointer] = pos;
    if (_ptr.length == 1) {
      if ((pos - _downPos).distance > 6) _moved = true;
      if (_grabbed) {
        _m.drag(pos, pos - old);
      } else if (_moved) {
        _m.pan(pos - old);
      }
    } else {
      final v = _ptr.values.take(2).toList();
      final dist = (v[0] - v[1]).distance;
      final focal = (v[0] + v[1]) / 2;
      if (_pinchDist > 8 && dist > 8) _m.zoom(focal, dist / _pinchDist);
      _m.pan(focal - _pinchFocal);
      _pinchDist = dist;
      _pinchFocal = focal;
    }
  }

  void _up(PointerEvent e) {
    final pos = _ptr.remove(e.pointer);
    if (pos == null) return;
    if (_ptr.isEmpty) {
      if (_grabbed) {
        _m.release();
        _grabbed = false;
      } else if (!_moved && e is PointerUpEvent && _m.time - _downTime < 0.4) {
        final now = _m.time;
        if (now - _lastTapTime < 0.32 && (pos - _lastTapPos).distance < 30) {
          _lastTapTime = -10;
          _m.doubleTap();
        } else {
          _lastTapTime = now;
          _lastTapPos = pos;
          _m.tap(pos);
        }
      }
    } else if (_ptr.length == 1) {
      _downPos = _ptr.values.first;
      _moved = true;
      _pinchDist = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            onPointerSignal: (e) {
              if (e is PointerScrollEvent) {
                _m.zoom(e.localPosition, math.exp(-e.scrollDelta.dy * 0.0015));
              }
            },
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
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
              child: ListenableBuilder(
                listenable: _m.hud,
                builder: (context, _) => Stack(
                  children: [
                    Align(alignment: Alignment.topLeft, child: _header()),
                    Align(alignment: Alignment.topRight, child: _infoBlock()),
                    Align(alignment: Alignment.bottomCenter, child: _bottom()),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GlyphButton(
          shape: GlyphShape.back,
          size: 30,
          onTap: () => Navigator.of(context).maybePop(),
        ),
        const SizedBox(height: 6),
        IgnorePointer(
          child: Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.title,
                    style: thin.copyWith(fontSize: 12, letterSpacing: 3.2)),
                Text(widget.kicker,
                    style: thin.copyWith(
                        fontSize: 10, letterSpacing: 2.0, color: Tone.ghost)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _infoBlock() {
    final small = thin.copyWith(fontSize: 10, color: Tone.dim);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        GlyphButton(
          shape: GlyphShape.info,
          size: 26,
          selected: _info,
          onTap: () => setState(() => _info = !_info),
        ),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: !_info
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Container(
                    width: 250,
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    decoration: BoxDecoration(
                      color: const Color(0xE6070709),
                      border: Border.all(color: Tone.line, width: 0.5),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('in symbols', style: small.copyWith(color: Tone.ghost)),
                        const SizedBox(height: 4),
                        for (final l in _m.formula)
                          Text(l,
                              style: thin.copyWith(fontStyle: FontStyle.italic)),
                        const SizedBox(height: 10),
                        Container(height: 0.5, color: Tone.line),
                        const SizedBox(height: 10),
                        for (final g in _m.gestures) Text(g, style: small),
                        const SizedBox(height: 10),
                        Text('${_m.fps.round()} fps',
                            style: small.copyWith(color: Tone.ghost)),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _bottom() {
    final steps = _m.steps;
    final i = _m.step;
    final controls = _m.controls;
    final cap = _m.caption;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 470),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (cap.isNotEmpty)
            IgnorePointer(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(cap,
                    textAlign: TextAlign.center,
                    style: thin.copyWith(fontSize: 10, color: Tone.dim)),
              ),
            ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
            decoration: BoxDecoration(
              color: const Color(0xD9070709),
              border: Border.all(color: Tone.line, width: 0.5),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  child: Text(
                    steps[i],
                    key: ValueKey(i),
                    textAlign: TextAlign.center,
                    style: thin.copyWith(
                        fontSize: 12.5, height: 1.65, letterSpacing: 0.25),
                  ),
                ),
                if (controls.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 28,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final c in controls)
                        ThinSlider(control: c, onChanged: _m.hud.ping),
                    ],
                  ),
                ],
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    GlyphButton(
                      shape: GlyphShape.prev,
                      enabled: i > 0,
                      size: 30,
                      onTap: () => _m.goStep(i - 1),
                    ),
                    for (var k = 0; k < steps.length; k++)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _m.goStep(k),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 10),
                          child: Container(
                            width: 5,
                            height: 5,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: k == i ? Tone.gold : Colors.transparent,
                              border: Border.all(
                                  color: k == i ? Tone.gold : Tone.ghost,
                                  width: 0.7),
                            ),
                          ),
                        ),
                      ),
                    GlyphButton(
                      shape: GlyphShape.next,
                      enabled: i < steps.length - 1,
                      size: 30,
                      onTap: () => _m.goStep(i + 1),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
