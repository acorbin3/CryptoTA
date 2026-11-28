import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/app_state.dart';
import 'package:ta_core/candle.dart';
import 'package:ta_core/overlay_defs.dart';
import 'viewport.dart';

const double axisWidth = 62;
const double timeAxisHeight = 34;
const Color upColor = Color(0xFF2EBD85);
const Color downColor = Color(0xFFF6465D);

/// Behind every chart; the same colour as the app background.
const Color chartBackground = Color(0xFF0B0E13);
const Color _gridColor = Color(0x2EFFFFFF);
const Color _axisText = Color(0xFFC3CAD5);

/// "Nice" tick spacing (1, 2 or 5 × 10^n) giving roughly [target] ticks.
double niceStep(double range, int target) {
  if (range <= 0 || !range.isFinite) return 1;
  final raw = range / target;
  final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final norm = raw / mag;
  final nice = norm < 1.5 ? 1 : (norm < 3.5 ? 2 : (norm < 7.5 ? 5 : 10));
  return nice * mag;
}

int decimalsForStep(double step) {
  if (step >= 1 || step <= 0) return 0;
  return (-(math.log(step) / math.ln10).floor()).clamp(0, 10);
}

final Map<int, NumberFormat> _formats = {};
String formatAxis(double value, int decimals) {
  if (value.abs() >= 1e9) return NumberFormat.compact().format(value);
  final f = _formats.putIfAbsent(decimals, () {
    return NumberFormat.decimalPatternDigits(
      locale: 'en_US',
      decimalDigits: decimals,
    );
  });
  return f.format(value);
}

/// Price text the way the header shows it: 2 decimals from 1 up, up to 6
/// significant decimals below.
///
/// Very small prices (SHIB in BTC is around 6e-11) keep four significant
/// digits: more decimals down to 1e-8, scientific notation below that,
/// instead of collapsing to "0.0".
String formatPrice(double value) {
  final a = value.abs();
  if (a >= 1) return formatAxis(value, 2);
  if (a > 0 && a < 1e-8) return value.toStringAsExponential(3);
  var decimals = 6;
  if (a > 0) {
    final leadingZeros = (-(math.log(a) / math.ln10)).ceil();
    decimals = math.max(6, leadingZeros + 3).clamp(6, 11);
  }
  var s = value.toStringAsFixed(decimals);
  s = s.replaceFirst(RegExp(r'0+$'), '');
  return s.endsWith('.') ? '${s}0' : s;
}

/// Axis tick text. Steps too small to fit the gutter as plain decimals are
/// written in scientific notation.
String formatAxisTick(double value, double step, int decimals) {
  if (step > 0 && step < 1e-6 && value != 0) {
    return value.toStringAsExponential(2);
  }
  return formatAxis(value, decimals);
}

/// Whole number with thousands separators, never abbreviated.
String formatFull(double value, int decimals) =>
    NumberFormat.decimalPatternDigits(
      locale: 'en_US',
      decimalDigits: decimals,
    ).format(value);

/// Compact value for legends (volume, indicator values).
String formatValue(double v) {
  final a = v.abs();
  if (a == 0) return '0';
  if (a >= 1e6) return NumberFormat.compact().format(v);
  if (a >= 100) return formatAxis(v, 2);
  if (a >= 1) return v.toStringAsFixed(2);
  if (a >= 0.01) return v.toStringAsFixed(4);
  return v.toStringAsFixed(6);
}

class _Scale {
  final double min;
  final double max;
  final double top;
  final double bottom;
  const _Scale(this.min, this.max, this.top, this.bottom);
  double y(double v) => max == min
      ? (top + bottom) / 2
      : bottom - (v - min) / (max - min) * (bottom - top);
}

abstract class _BasePainter extends CustomPainter {
  final ChartViewport viewport;
  _BasePainter(this.viewport) : super(repaint: viewport);

  double slotWidth(Size size) => (size.width - axisWidth) / viewport.visible;
  double xOf(Size size, num slot) =>
      (slot - viewport.start + 0.5) * slotWidth(size);
  int get firstSlot => viewport.start.floor().clamp(0, 1 << 30);
  int get lastSlot => (viewport.start + viewport.visible).ceil();

  void drawText(
    Canvas canvas,
    String text,
    Offset at, {
    Color color = _axisText,
    double size = 11,
    TextAlign align = TextAlign.left,
    double width = 0,
    Color? background,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: size),
      ),
      textDirection: ui.TextDirection.ltr,
      textAlign: align,
    )..layout(minWidth: width, maxWidth: width == 0 ? double.infinity : width);
    if (background != null) {
      canvas.drawRect(
        Rect.fromLTWH(at.dx - 2, at.dy - 1, tp.width + 4, tp.height + 2),
        Paint()..color = background,
      );
    }
    tp.paint(canvas, at);
  }

  /// Horizontal grid lines with value labels in the right gutter.
  ///
  /// A label that would sit under the live price tag at [avoidY] is left
  /// out (its grid line stays), so the two never overlap.
  void drawValueAxis(
    Canvas canvas,
    Size size,
    _Scale scale, {
    int ticks = 5,
    double? avoidY,
  }) {
    final grid = Paint()
      ..color = _gridColor
      ..strokeWidth = 0.5;
    final plotW = size.width - axisWidth;
    final step = niceStep(scale.max - scale.min, ticks);
    final decimals = decimalsForStep(step);
    if (step <= 0 || !step.isFinite) return;
    var v = (scale.min / step).ceil() * step;
    var guard = 0;
    while (v <= scale.max && guard++ < 50) {
      final y = scale.y(v);
      canvas.drawLine(Offset(0, y), Offset(plotW, y), grid);
      if (avoidY == null || (y - avoidY).abs() >= 14) {
        drawText(
          canvas,
          formatAxisTick(v, step, decimals),
          Offset(plotW + 4, y - 7),
        );
      }
      v += step;
    }
    canvas.drawLine(Offset(plotW, 0), Offset(plotW, size.height), grid);
  }

  /// Slots that get a vertical grid line (and a time label on the price
  /// chart), spaced at least ~95 px apart.
  Iterable<int> gridSlots(Size size) sync* {
    final sw = slotWidth(size);
    if (sw <= 0) return;
    final every = math.max(1, (95 / sw).ceil());
    final first = (firstSlot / every).ceil() * every;
    for (var s = first; s <= lastSlot; s += every) {
      final x = xOf(size, s);
      if (x > 30 && x < size.width - axisWidth - 10) yield s;
    }
  }

  void drawVerticalGrid(Canvas canvas, Size size, double bottom) {
    final grid = Paint()
      ..color = _gridColor
      ..strokeWidth = 0.5;
    for (final s in gridSlots(size)) {
      final x = xOf(size, s);
      canvas.drawLine(Offset(x, 0), Offset(x, bottom), grid);
    }
  }

  void drawCrosshairLine(Canvas canvas, Size size, double bottom) {
    final slot = viewport.crosshair;
    if (slot == null) return;
    final x = xOf(size, slot);
    if (x < 0 || x > size.width - axisWidth) return;
    canvas.drawLine(
      Offset(x, 0),
      Offset(x, bottom),
      Paint()
        ..color = const Color(0xAAFFFFFF)
        ..strokeWidth = 1,
    );
  }

  /// Draws one series. Gaps (nulls) break the line unless [connectGaps].
  void drawSeries(
    Canvas canvas,
    Size size,
    PlotLine line,
    _Scale scale, {
    bool connectGaps = false,
  }) {
    final paint = Paint()
      ..color = line.color
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    final values = line.values;
    final from = (firstSlot - line.shift - 1).clamp(0, values.length);
    final to = (lastSlot - line.shift + 2).clamp(0, values.length);
    if (from >= to) return;

    if (line.type == LineType.scatter) {
      final dot = Paint()..color = line.color;
      final r = (slotWidth(size) * 0.28).clamp(1.0, 3.0);
      for (var i = from; i < to; i++) {
        final v = values[i];
        if (v == null) continue;
        canvas.drawCircle(
          Offset(xOf(size, i + line.shift), scale.y(v)),
          r,
          dot,
        );
      }
      return;
    }

    final path = Path();
    var pen = false;
    double? prevY;
    var start = from;
    if (connectGaps) {
      // include the nearest point left of the window so the line enters it
      while (start > 0 && values[start] == null) {
        start--;
      }
    }
    var end = to;
    if (connectGaps) {
      while (end < values.length && values[end - 1] == null) {
        end++;
      }
    }
    for (var i = start; i < end; i++) {
      final v = values[i];
      if (v == null) {
        if (!connectGaps) pen = false;
        continue;
      }
      final x = xOf(size, i + line.shift);
      final y = scale.y(v);
      if (!pen) {
        path.moveTo(x, y);
        pen = true;
      } else if (line.type == LineType.pivot && prevY != null) {
        // pivot levels are flat per day/week: step instead of slanting
        path.lineTo(x, prevY);
        if (prevY != y) path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
      prevY = y;
    }
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, 0, size.width - axisWidth, size.height));
    canvas.drawPath(path, paint);
    canvas.restore();
  }

  /// Min/max of a series inside the visible window.
  (double, double)? visibleRange(PlotLine line) {
    final values = line.values;
    final from = (firstSlot - line.shift).clamp(0, values.length);
    final to = (lastSlot - line.shift + 1).clamp(0, values.length);
    double? lo, hi;
    for (var i = from; i < to; i++) {
      final v = values[i];
      if (v == null) continue;
      if (lo == null || v < lo) lo = v;
      if (hi == null || v > hi) hi = v;
    }
    return lo == null ? null : (lo, hi!);
  }
}

String _two(int v) => v.toString().padLeft(2, '0');
const _months = [
  'JAN',
  'FEB',
  'MAR',
  'APR',
  'MAY',
  'JUN',
  'JUL',
  'AUG',
  'SEP',
  'OCT',
  'NOV',
  'DEC',
];

/// Two-line label for a candle start time, in local time.
(String, String) timeLabel(int epochSeconds, int periodSeconds) {
  final t = DateTime.fromMillisecondsSinceEpoch(epochSeconds * 1000);
  if (periodSeconds >= 86400) {
    return ('${_months[t.month - 1]} ${t.day}', '${t.year}');
  }
  final h12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final ampm = t.hour < 12 ? 'AM' : 'PM';
  return (
    '${_two(h12)}:${_two(t.minute)} $ampm',
    '${_months[t.month - 1]} ${t.day}',
  );
}

/// Start time of a slot, extrapolated past the newest candle.
int slotTime(List<Candle> candles, int slot) {
  if (candles.isEmpty) return 0;
  if (slot < candles.length) {
    return candles[slot.clamp(0, candles.length - 1)].time;
  }
  final last = candles.last;
  return last.time + (slot - candles.length + 1) * last.period;
}

class PricePainter extends _BasePainter {
  final ChartModel model;
  final double? livePrice;
  final List<(int, int?)>? trades;
  final double topBand;

  PricePainter(
    super.viewport,
    this.model,
    this.livePrice,
    this.trades,
    this.topBand,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final candles = model.candles;
    final bottom = size.height - timeAxisHeight;
    final plotW = size.width - axisWidth;
    canvas.drawRect(Offset.zero & size, Paint()..color = chartBackground);
    if (candles.isEmpty || plotW <= 0) return;

    // ---- value range over what is visible ----
    double? lo, hi;
    final from = firstSlot.clamp(0, candles.length);
    final to = (lastSlot + 1).clamp(0, candles.length);
    for (var i = from; i < to; i++) {
      final c = candles[i];
      if (lo == null || c.low < lo) lo = c.low;
      if (hi == null || c.high > hi) hi = c.high;
    }
    final candleLo = lo, candleHi = hi;
    for (final line in model.mainLines) {
      final r = visibleRange(line);
      if (r == null) continue;
      // far-away levels (pivots, stops) must not flatten the candles
      if (candleLo != null && candleHi != null) {
        final span = math.max(candleHi - candleLo, candleHi * 1e-6);
        if (r.$1 < candleLo - span * 1.5 || r.$2 > candleHi + span * 1.5) {
          continue;
        }
      }
      if (lo == null || r.$1 < lo) lo = r.$1;
      if (hi == null || r.$2 > hi) hi = r.$2;
    }
    if (lo == null || hi == null) {
      lo = candles.last.low;
      hi = candles.last.high;
    }
    if (hi == lo) {
      hi = hi + (hi.abs() * 0.01 + 1e-9);
      lo = lo - (lo.abs() * 0.01 + 1e-9);
    }
    final pad = (hi - lo) * 0.04;
    final scale = _Scale(lo - pad, hi + pad, topBand, bottom - 4);

    final tagPrice = livePrice;
    drawValueAxis(
      canvas,
      size,
      scale,
      ticks: 6,
      avoidY: tagPrice != null && tagPrice >= scale.min && tagPrice <= scale.max
          ? scale.y(tagPrice)
          : null,
    );
    drawVerticalGrid(canvas, size, bottom);

    // ---- time labels ----
    final period = candles.last.period;
    for (final s in gridSlots(size)) {
      final label = timeLabel(slotTime(candles, s), period);
      final x = xOf(size, s);
      drawText(
        canvas,
        '${label.$1}\n${label.$2}',
        Offset(x - 45, bottom + 3),
        width: 90,
        align: TextAlign.center,
        size: 10.5,
      );
    }
    canvas.drawLine(
      Offset(0, bottom),
      Offset(size.width, bottom),
      Paint()
        ..color = _gridColor
        ..strokeWidth = 0.5,
    );

    // ---- candles ----
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, 0, plotW, bottom));
    final sw = slotWidth(size);
    final bodyW = math.max(1.0, sw * 0.7);
    final up = Paint()..color = upColor;
    final down = Paint()..color = downColor;
    for (var i = from; i < to; i++) {
      final c = candles[i];
      final paint = c.close >= c.open ? up : down;
      final x = xOf(size, i);
      paint.strokeWidth = 1;
      canvas.drawLine(
        Offset(x, scale.y(c.high)),
        Offset(x, scale.y(c.low)),
        paint,
      );
      final yo = scale.y(c.open), yc = scale.y(c.close);
      final top = math.min(yo, yc);
      final h = math.max(1.0, (yo - yc).abs());
      canvas.drawRect(Rect.fromLTWH(x - bodyW / 2, top, bodyW, h), paint);
    }
    canvas.restore();

    // ---- overlays ----
    for (final line in model.mainLines) {
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(0, 0, plotW, bottom));
      drawSeries(
        canvas,
        size,
        line,
        scale,
        connectGaps: line.label == 'Zig Zag',
      );
      canvas.restore();
    }

    // ---- backtest trades ----
    final t = trades;
    if (t != null) {
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(0, 0, plotW, bottom));
      final buy = Paint()
        ..color = upColor
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      final sell = Paint()
        ..color = downColor
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      const s = 6.0;
      for (final (entry, exit) in t) {
        if (entry < candles.length) {
          final x = xOf(size, entry);
          final y = scale.y(candles[entry].low) + 6;
          canvas.drawPath(
            Path()
              ..moveTo(x - s, y + s)
              ..lineTo(x, y)
              ..lineTo(x + s, y + s),
            buy,
          );
        }
        if (exit != null && exit < candles.length) {
          final x = xOf(size, exit);
          final y = scale.y(candles[exit].high) - 6;
          canvas.drawPath(
            Path()
              ..moveTo(x - s, y - s)
              ..lineTo(x, y)
              ..lineTo(x + s, y - s),
            sell,
          );
        }
      }
      canvas.restore();
    }

    // ---- live price line ----
    final price = livePrice;
    if (price != null && price >= scale.min && price <= scale.max) {
      final y = scale.y(price);
      final rising = candles.last.close >= candles.last.open;
      final color = rising ? upColor : downColor;
      final dash = Paint()
        ..color = color.withValues(alpha: 0.8)
        ..strokeWidth = 1;
      for (var x = 0.0; x < plotW; x += 8) {
        canvas.drawLine(Offset(x, y), Offset(x + 4, y), dash);
      }
      drawText(
        canvas,
        formatPrice(price),
        Offset(plotW + 4, y - 7),
        color: Colors.white,
        background: color.withValues(alpha: 0.85),
      );
    }

    // ---- crosshair ----
    drawCrosshairLine(canvas, size, bottom);
    final slot = viewport.crosshair;
    if (slot != null) {
      final x = xOf(size, slot);
      if (x >= 0 && x <= plotW) {
        final label = timeLabel(slotTime(candles, slot), period);
        drawText(
          canvas,
          '${label.$1}  ${label.$2}',
          Offset((x - 55).clamp(0, plotW - 110), bottom + 3),
          width: 110,
          align: TextAlign.center,
          color: Colors.black,
          background: Colors.white,
        );
        if (slot < candles.length) {
          final y = scale.y(candles[slot].close);
          canvas.drawLine(
            Offset(0, y),
            Offset(plotW, y),
            Paint()
              ..color = const Color(0x77FFFFFF)
              ..strokeWidth = 0.7,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(PricePainter old) =>
      old.model != model ||
      old.livePrice != livePrice ||
      old.trades != trades ||
      old.topBand != topBand;
}

class PanelPainter extends _BasePainter {
  final PanelModel panel;
  final List<Candle> candles;
  final double topBand;

  PanelPainter(super.viewport, this.panel, this.candles, this.topBand);

  @override
  void paint(Canvas canvas, Size size) {
    final plotW = size.width - axisWidth;
    canvas.drawRect(Offset.zero & size, Paint()..color = chartBackground);
    canvas.drawLine(
      Offset.zero,
      Offset(size.width, 0),
      Paint()
        ..color = _gridColor
        ..strokeWidth = 1,
    );
    if (plotW <= 0) return;

    double? lo, hi;
    var hasBars = false;
    for (final line in panel.lines) {
      if (line.type == LineType.bar) hasBars = true;
      final r = visibleRange(line);
      if (r == null) continue;
      if (lo == null || r.$1 < lo) lo = r.$1;
      if (hi == null || r.$2 > hi) hi = r.$2;
    }
    if (lo == null || hi == null) {
      drawVerticalGrid(canvas, size, size.height);
      return;
    }
    if (hasBars) {
      if (lo > 0) lo = 0;
      if (hi < 0) hi = 0;
    }
    if (hi == lo) {
      hi = hi + (hi.abs() * 0.05 + 1e-9);
      lo = lo - (lo.abs() * 0.05 + 1e-9);
    }
    final pad = (hi - lo) * 0.06;
    final scale = _Scale(
      hasBars && lo == 0 ? 0 : lo - pad,
      hi + pad,
      topBand,
      size.height - 4,
    );

    drawValueAxis(canvas, size, scale, ticks: 3);
    drawVerticalGrid(canvas, size, size.height);
    if (scale.min < 0 && scale.max > 0) {
      canvas.drawLine(
        Offset(0, scale.y(0)),
        Offset(plotW, scale.y(0)),
        Paint()
          ..color = const Color(0x88FFFFFF)
          ..strokeWidth = 0.7,
      );
    }

    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, 0, plotW, size.height));
    final sw = slotWidth(size);
    final barW = math.max(1.0, sw * 0.7);
    for (final line in panel.lines.where((l) => l.type == LineType.bar)) {
      final values = line.values;
      final from = firstSlot.clamp(0, values.length);
      final to = (lastSlot + 1).clamp(0, values.length);
      final paint = Paint();
      final zero = scale.y(0);
      for (var i = from; i < to; i++) {
        final v = values[i];
        if (v == null) continue;
        if (panel.kind == OverlayKind.volumeBars && i < candles.length) {
          paint.color = candles[i].close >= candles[i].open
              ? upColor
              : downColor;
        } else {
          paint.color = v >= 0 ? upColor : downColor;
        }
        final y = scale.y(v);
        canvas.drawRect(
          Rect.fromLTRB(
            xOf(size, i) - barW / 2,
            math.min(y, zero),
            xOf(size, i) + barW / 2,
            math.max(y, zero),
          ),
          paint,
        );
      }
    }
    canvas.restore();
    for (final line in panel.lines.where((l) => l.type != LineType.bar)) {
      drawSeries(canvas, size, line, scale);
    }
    drawCrosshairLine(canvas, size, size.height);
  }

  @override
  bool shouldRepaint(PanelPainter old) =>
      old.panel != panel || old.candles != candles || old.topBand != topBand;
}

/// Small line chart for the market list: one line, green when the series
/// ends at or above where it started and red otherwise, over a soft fill.
class SparklinePainter extends CustomPainter {
  final List<double> values;
  SparklinePainter(this.values);

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final step = math.max(1, values.length ~/ 40);
    final pts = <double>[
      for (var i = 0; i < values.length; i += step) values[i],
    ];
    if (pts.last != values.last) pts.add(values.last);
    var lo = pts.reduce(math.min), hi = pts.reduce(math.max);
    if (hi == lo) {
      hi += 1;
      lo -= 1;
    }
    final color = pts.last >= pts.first ? upColor : downColor;
    double x(int i) => i / (pts.length - 1) * size.width;
    double y(double v) =>
        size.height - 2 - (v - lo) / (hi - lo) * (size.height - 4);
    final line = Path()..moveTo(x(0), y(pts[0]));
    for (var i = 1; i < pts.length; i++) {
      line.lineTo(x(i), y(pts[i]));
    }
    final fill = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, size.height), [
          color.withValues(alpha: 0.28),
          color.withValues(alpha: 0),
        ]),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(SparklinePainter old) => old.values != values;
}
