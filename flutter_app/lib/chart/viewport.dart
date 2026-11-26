import 'package:flutter/foundation.dart';

/// The horizontal window shared by the price chart and every indicator
/// chart, so they pan, zoom and show the crosshair together.
class ChartViewport extends ChangeNotifier {
  static const double minVisible = 12;
  static const double defaultVisible = 120;

  /// Number of candle slots, including empty padding on the right.
  int total = 0;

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
  double get _maxStart =>
      (total - visible).clamp(0, double.infinity).toDouble();
  bool get atRightEdge => start >= _maxStart - 0.5;

  /// Shows the most recent candles.
  void reset(int newTotal) {
    total = newTotal;
    visible = defaultVisible.clamp(minVisible, _maxVisible).toDouble();
    start = _maxStart;
    crosshair = null;
    notifyListeners();
  }

  /// Updates the slot count after a refresh, keeping the view where it was
  /// (or glued to the newest candle if it was already there).
  void setTotal(int newTotal) {
    if (newTotal == total) return;
    final glued = atRightEdge;
    total = newTotal;
    visible = visible.clamp(minVisible, _maxVisible).toDouble();
    start = glued ? _maxStart : start.clamp(0, _maxStart).toDouble();
    if (crosshair != null && crosshair! >= total) crosshair = null;
    notifyListeners();
  }

  /// [added] slots were put in front of the first one: keeps the same
  /// candles in view.
  void shiftBy(int added, int newTotal) {
    total = newTotal;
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
