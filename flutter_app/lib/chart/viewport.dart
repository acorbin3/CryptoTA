import 'package:flutter/foundation.dart';

/// The horizontal window shared by the price chart and every indicator
/// chart, so they pan, zoom and show the crosshair together.
class ChartViewport extends ChangeNotifier {
  static const double minVisible = 12;
  static const double defaultVisible = 120;

  /// Number of candle slots, including empty padding on the right.
  int total = 0;

  /// How many of the slots hold candles; the rest is padding on the right
  /// for indicators drawn ahead of the price. Zero when not known.
  int candles = 0;

  /// Index of the slot at the left edge (fractional while panning).
  double start = 0;

  /// How many slots fit across the chart.
  double visible = defaultVisible;

  /// Slot under the crosshair, or null when it is hidden.
  int? crosshair;

  /// True while two fingers are on the charts. Not part of what is drawn,
  /// so changing it notifies nobody.
  bool pinching = false;

  /// True if the touch sequence in progress has included a pinch.
  bool pinched = false;

  double get _maxVisible => total < minVisible ? minVisible : total.toDouble();

  /// The furthest right the view can go. Indicators such as the Ichimoku
  /// cloud add many empty slots after the last candle; the view never goes
  /// so far into them that no candle is left on screen.
  double get _maxStart {
    var max = total - visible;
    if (candles > 0) {
      final keepInView = candles - visible * 0.25;
      if (keepInView < max) max = keepInView;
    }
    return max.clamp(0, double.infinity).toDouble();
  }

  bool get atRightEdge => start >= _maxStart - 0.5;

  /// Shows the most recent candles.
  void reset(int newTotal, {int candles = 0}) {
    total = newTotal;
    this.candles = candles.clamp(0, newTotal);
    visible = defaultVisible.clamp(minVisible, _maxVisible).toDouble();
    start = _maxStart;
    crosshair = null;
    notifyListeners();
  }

  /// Updates the slot count after a refresh, keeping the view where it was
  /// (or glued to the newest candle if it was already there).
  void setTotal(int newTotal, {int candles = 0}) {
    final newCandles = candles.clamp(0, newTotal);
    if (newTotal == total && newCandles == this.candles) return;
    final glued = atRightEdge;
    final addedCandles = this.candles > 0 && newCandles > 0
        ? newCandles - this.candles
        : null;
    total = newTotal;
    this.candles = newCandles;
    visible = visible.clamp(minVisible, _maxVisible).toDouble();
    if (!glued) {
      start = start.clamp(0, _maxStart).toDouble();
    } else if (addedCandles != null) {
      // follow the newest candle; padding that an indicator added or
      // removed on the right must not move the candles
      start = (start + addedCandles).clamp(0, _maxStart).toDouble();
    } else {
      start = _maxStart;
    }
    if (crosshair != null && crosshair! >= total) crosshair = null;
    notifyListeners();
  }

  /// [added] slots were put in front of the first one: keeps the same
  /// candles in view.
  void shiftBy(int added, int newTotal) {
    total = newTotal;
    if (candles > 0) candles = (candles + added).clamp(0, newTotal);
    start = (start + added).clamp(0, _maxStart).toDouble();
    if (crosshair != null) crosshair = (crosshair! + added).clamp(0, total - 1);
    notifyListeners();
  }

  void panBy(double slots) {
    final next = (start + slots).clamp(0, _maxStart).toDouble();
    if (next == start) return;
    start = next;
    notifyListeners();
  }

  /// Zooms by [factor] (>1 zooms in) keeping the slot at [focus] (0..1
  /// across the chart) under the fingers.
  void zoomBy(double factor, double focus) {
    if (factor <= 0) return;
    final anchor = start + visible * focus;
    final next = (visible / factor).clamp(minVisible, _maxVisible).toDouble();
    if (next == visible) return;
    visible = next;
    start = (anchor - visible * focus).clamp(0, _maxStart).toDouble();
    notifyListeners();
  }

  void setCrosshair(int? slot) {
    final next = slot == null || total == 0 ? null : slot.clamp(0, total - 1);
    if (next == crosshair) return;
    crosshair = next;
    notifyListeners();
  }
}
