import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../data/app_state.dart';
import 'package:ta_core/candle.dart';
import 'painters.dart';
import 'viewport.dart';

/// Pan (drag), crosshair (long-press and drag) and reset (double-tap) for
/// one chart. All charts share one [ChartViewport]; pinch zoom is handled
/// by the [ChartPinchArea] around them.
class ChartGestures extends StatefulWidget {
  final ChartViewport viewport;
  final Widget child;
  const ChartGestures({super.key, required this.viewport, required this.child});

  @override
  State<ChartGestures> createState() => _ChartGesturesState();
}

class _ChartGesturesState extends State<ChartGestures>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fling;
  double _flingLast = 0;
  double _width = 1;

  ChartViewport get vp => widget.viewport;
  double get _plotWidth => (_width - axisWidth).clamp(1, double.infinity);
  double get _slotWidth => _plotWidth / vp.visible;

  void _onFling() {
    final delta = _fling.value - _flingLast;
    _flingLast = _fling.value;
    vp.panBy(-delta / _slotWidth);
  }

  int _slotAt(double x) => (vp.start + x / _slotWidth).floor();

  @override
  void initState() {
    super.initState();
    // created here, not lazily: a chart that is never touched must still
    // have something to dispose
    _fling = AnimationController.unbounded(vsync: this)..addListener(_onFling);
  }

  @override
  void dispose() {
    _fling.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _width = constraints.maxWidth;
        return Listener(
          onPointerDown: (_) => _fling.stop(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: (d) {
              if (vp.pinching) return;
              if (vp.crosshair != null) {
                vp.setCrosshair(_slotAt(d.localPosition.dx));
              } else {
                vp.panBy(-d.delta.dx / _slotWidth);
              }
            },
            onHorizontalDragEnd: (d) {
              // no fling out of a pinch: the last finger to lift would
              // throw the chart sideways
              if (vp.pinched || vp.crosshair != null) return;
              final v = d.primaryVelocity ?? 0;
              if (v.abs() < 150) return;
              _flingLast = 0;
              _fling.value = 0;
              _fling.animateWith(FrictionSimulation(0.02, 0, v));
            },
            onLongPressStart: (d) {
              if (vp.pinching) return;
              vp.setCrosshair(_slotAt(d.localPosition.dx));
            },
            onLongPressMoveUpdate: (d) {
              if (vp.pinching) return;
              vp.setCrosshair(_slotAt(d.localPosition.dx));
            },
            onTap: () => vp.setCrosshair(null),
            onDoubleTap: () => vp.reset(vp.total, candles: vp.candles),
            child: widget.child,
          ),
        );
      },
    );
  }
}

/// Two-finger zoom for every chart inside it. The fingers may be on
/// different charts (the indicator panels are short) and at any angle.
/// While two fingers are down nothing else reacts: no list scrolling, no
/// pull-to-refresh, no crosshair. If one finger lifts, the other pans.
class ChartPinchArea extends StatefulWidget {
  final ChartViewport viewport;
  final Widget child;
  const ChartPinchArea({
    super.key,
    required this.viewport,
    required this.child,
  });

  @override
  State<ChartPinchArea> createState() => _ChartPinchAreaState();
}

class _ChartPinchAreaState extends State<ChartPinchArea> {
  /// Below this finger spacing the ratio between two readings is noise.
  static const _minSpan = 24.0;

  double? _span;
  double? _midX;

  ChartViewport get vp => widget.viewport;

  double get _plotWidth {
    final box = context.findRenderObject() as RenderBox?;
    final width = box != null && box.hasSize ? box.size.width : 1.0;
    return (width - axisWidth).clamp(1, double.infinity);
  }

  double _localX(Offset global) {
    final box = context.findRenderObject() as RenderBox?;
    return box == null ? global.dx : box.globalToLocal(global).dx;
  }

  void _onTouches(_PinchRecognizer r) {
    final pts = r.positions.values.toList();
    if (pts.isEmpty) vp.pinched = false; // a new touch sequence starts clean
    vp.pinching = pts.length >= 2;
    if (vp.pinching) vp.pinched = true;
    // a finger arrived or left: measure from here, don't jump
    _span = pts.length >= 2 ? (pts[0] - pts[1]).distance : null;
    _midX = switch (pts.length) {
      0 => null,
      1 => _localX(pts[0]),
      _ => _localX((pts[0] + pts[1]) / 2),
    };
  }

  void _onMove(_PinchRecognizer r) {
    final pts = r.positions.values.toList();
    final plot = _plotWidth;
    if (pts.length >= 2) {
      final span = (pts[0] - pts[1]).distance;
      final midX = _localX((pts[0] + pts[1]) / 2);
      final previous = _span;
      final previousMid = _midX ?? midX;
      _midX = midX;
      if (span < _minSpan) return; // keep the last good span as baseline
      _span = span;
      if (previous != null && previous >= _minSpan) {
        vp.zoomBy(span / previous, (previousMid / plot).clamp(0.0, 1.0));
      }
      // both fingers sliding the same way drags the chart along
      vp.panBy(-(midX - previousMid) / (plot / vp.visible));
    } else if (pts.length == 1 && r.owns(r.positions.keys.first)) {
      // what is left of a pinch: one finger pans
      final x = _localX(pts[0]);
      final previous = _midX ?? x;
      _midX = x;
      if (vp.crosshair == null) vp.panBy(-(x - previous) / (plot / vp.visible));
    }
  }

  @override
  void dispose() {
    vp.pinching = false;
    vp.pinched = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: {
        _PinchRecognizer:
            GestureRecognizerFactoryWithHandlers<_PinchRecognizer>(
              () => _PinchRecognizer(),
              (r) => r
                ..onTouchesChanged = _onTouches
                ..onMove = _onMove,
            ),
      },
      child: widget.child,
    );
  }
}

/// Follows every finger on the charts. It stays out of the way for one
/// finger and takes over the moment a second one lands, which cancels
/// whatever else was waiting on those fingers (scroll, long-press, tap).
class _PinchRecognizer extends OneSequenceGestureRecognizer {
  final Map<int, Offset> positions = {};
  final Set<int> _owned = {};
  void Function(_PinchRecognizer)? onTouchesChanged;
  void Function(_PinchRecognizer)? onMove;

  /// Whether this recognizer won [pointer] (so nothing else handles it).
  bool owns(int pointer) => _owned.contains(pointer);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (positions.isEmpty) onTouchesChanged?.call(this);
    super.addAllowedPointer(event);
    positions[event.pointer] = event.position;
    onTouchesChanged?.call(this);
    if (positions.length >= 2) resolve(GestureDisposition.accepted);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) {
      if (!positions.containsKey(event.pointer)) return;
      positions[event.pointer] = event.position;
      onMove?.call(this);
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      positions.remove(event.pointer);
      _owned.remove(event.pointer);
      onTouchesChanged?.call(this);
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void acceptGesture(int pointer) {
    if (positions.containsKey(pointer)) _owned.add(pointer);
  }

  @override
  void rejectGesture(int pointer) {
    // keep following the finger: it may still become half of a pinch
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    positions.clear();
    _owned.clear();
  }

  @override
  String get debugDescription => 'chart pinch';
}

/// Coloured dots + labels (+ the value under the crosshair or the newest
/// value) for a set of series.
class Legend extends StatelessWidget {
  final ChartViewport viewport;
  final List<PlotLine> lines;
  final List<Candle> candles;
  final String? title;
  final bool showOhlc;
  const Legend({
    super.key,
    required this.viewport,
    required this.lines,
    required this.candles,
    this.title,
    this.showOhlc = false,
  });

  double? _valueAt(PlotLine line, int? slot) {
    final values = line.values;
    if (slot != null) {
      final i = slot - line.shift;
      return i >= 0 && i < values.length ? values[i] : null;
    }
    for (var i = values.length - 1; i >= 0; i--) {
      if (values[i] != null) return values[i];
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return IgnorePointer(
      // legends sit on top of the plot: cap how far they grow
      child: MediaQuery(
        data: media.copyWith(
          textScaler: media.textScaler.clamp(maxScaleFactor: 1.3),
        ),
        child: ListenableBuilder(
          listenable: viewport,
          builder: (context, _) {
            final slot = viewport.crosshair;
            const style = TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              height: 1.25,
              shadows: [
                Shadow(color: Colors.black, blurRadius: 3),
                Shadow(color: Colors.black, blurRadius: 3),
              ],
            );
            final items = <Widget>[];
            if (title != null) items.add(Text(title!, style: style));
            if (showOhlc && slot != null && slot < candles.length) {
              final c = candles[slot];
              items.add(
                Text(
                  'O ${formatPrice(c.open)}  H ${formatPrice(c.high)}  '
                  'L ${formatPrice(c.low)}  C ${formatPrice(c.close)}  '
                  'V ${formatValue(c.volume)}',
                  style: style.copyWith(
                    color: c.close >= c.open ? upColor : downColor,
                  ),
                ),
              );
            }
            for (final line in lines) {
              final v = _valueAt(line, slot);
              items.add(
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      margin: const EdgeInsets.only(right: 4),
                      decoration: BoxDecoration(
                        color: line.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Text(
                      v == null
                          ? line.label
                          : '${line.label} ${formatValue(v)}',
                      style: style,
                    ),
                  ],
                ),
              );
            }
            return Wrap(spacing: 10, runSpacing: 1, children: items);
          },
        ),
      ),
    );
  }
}

/// The candlestick chart with overlays, trade markers and the live price.
class PriceChart extends StatelessWidget {
  final AppState state;
  const PriceChart({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final model = state.model;
    // Rows of legend text the chart keeps clear at the top.
    final rows = 1 + (model.mainLines.length / 2).ceil().clamp(0, 5);
    final topBand = 10.0 + rows * 15;
    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        children: [
          Positioned.fill(
            child: ChartGestures(
              viewport: state.viewport,
              child: CustomPaint(
                painter: PricePainter(
                  state.viewport,
                  model,
                  state.livePrice,
                  state.tradeMarkers,
                  topBand,
                ),
              ),
            ),
          ),
          // no room for the watermark on a squeezed chart
          if (constraints.maxHeight >= 220)
            Positioned(
              left: 6,
              bottom: timeAxisHeight + 4,
              child: IgnorePointer(
                child: Opacity(
                  opacity: 0.9,
                  child: Image.asset('assets/crypto_ta_logo.png', width: 120),
                ),
              ),
            ),
          Positioned(
            left: 8,
            top: 5,
            right: axisWidth + 4,
            child: Legend(
              viewport: state.viewport,
              lines: model.mainLines,
              candles: model.candles,
              title: model.mainLines.isEmpty ? 'Candlesticks' : null,
              showOhlc: true,
            ),
          ),
        ],
      ),
    );
  }
}

/// One indicator chart under the price chart.
class PanelChart extends StatelessWidget {
  final AppState state;
  final PanelModel panel;
  const PanelChart({super.key, required this.state, required this.panel});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: ChartGestures(
            viewport: state.viewport,
            child: CustomPaint(
              painter: PanelPainter(
                state.viewport,
                panel,
                state.model.candles,
                22,
              ),
            ),
          ),
        ),
        Positioned(
          left: 8,
          top: 4,
          right: axisWidth + 4,
          child: Legend(
            viewport: state.viewport,
            lines: panel.lines,
            candles: state.model.candles,
          ),
        ),
      ],
    );
  }
}
