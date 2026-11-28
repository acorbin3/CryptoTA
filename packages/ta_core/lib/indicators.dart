/// Technical-analysis math. It started as a port of the ta4j 0.9 vendored in
/// the old Android app; the indicators that ta4j has since corrected (ATR,
/// ADX, RSI, Fisher, Parabolic SAR, Ichimoku, Random Walk Index, close
/// location value) follow the corrected, textbook definitions instead, so
/// they agree with other charting tools.
///
/// Series are plain `List<double>` with one slot per candle. `double.nan`
/// plays the role of ta4j's `Decimal.NaN`: it propagates through arithmetic,
/// every comparison against it is false, and dividing by zero yields it
/// (ta4j never produces infinities). [computeOverlay] turns NaN into `null`.
///
/// Early-index behaviour: an SMA averages a partial window, an EMA is that
/// partial SMA until its window is full, and Wilder-smoothed series ([rma])
/// do the same. Nothing is blanked for being "unstable".
library;

import 'dart:math' as math;

import 'candle.dart';
import 'overlay_defs.dart';

const double _nan = double.nan;

// ---------------------------------------------------------------------------
// Decimal-like arithmetic
// ---------------------------------------------------------------------------

/// ta4j `Decimal.dividedBy`: NaN when either side is NaN or the divisor is 0.
double _div(double a, double b) =>
    (a.isNaN || b.isNaN || b == 0) ? _nan : a / b;

double _max(double a, double b) =>
    (a.isNaN || b.isNaN) ? _nan : (a >= b ? a : b);

double _min(double a, double b) =>
    (a.isNaN || b.isNaN) ? _nan : (a <= b ? a : b);

List<double> _filled(int n, [double v = _nan]) => List<double>.filled(n, v);

List<double> _zip(
  List<double> a,
  List<double> b,
  double Function(double, double) f,
) {
  return [for (var i = 0; i < a.length; i++) f(a[i], b[i])];
}

// ---------------------------------------------------------------------------
// Price series
// ---------------------------------------------------------------------------

List<double> openPrices(List<Candle> c) => [for (final x in c) x.open];
List<double> highPrices(List<Candle> c) => [for (final x in c) x.high];
List<double> lowPrices(List<Candle> c) => [for (final x in c) x.low];
List<double> closePrices(List<Candle> c) => [for (final x in c) x.close];
List<double> volumes(List<Candle> c) => [for (final x in c) x.volume];

/// (high + low + close) / 3
List<double> typicalPrices(List<Candle> c) => [
  for (final x in c) (x.high + x.low + x.close) / 3,
];

/// A series holding [value] at every index (ta4j `ConstantIndicator`), for
/// crossing a line against a fixed threshold.
List<double> constantSeries(int length, double value) => _filled(length, value);

// ---------------------------------------------------------------------------
// Reusable building blocks (exported; the backtester uses them)
// ---------------------------------------------------------------------------

double _smaAt(List<double> src, int timeFrame, int index) {
  var sum = 0.0;
  for (var i = math.max(0, index - timeFrame + 1); i <= index; i++) {
    sum += src[i];
  }
  return _div(sum, math.min(timeFrame, index + 1).toDouble());
}

/// ta4j `SMAIndicator`: before the window is full it averages what there is.
List<double> sma(List<double> src, int timeFrame) => [
  for (var i = 0; i < src.length; i++) _smaAt(src, timeFrame, i),
];

/// ta4j `EMAIndicator`: the partial SMA while `index + 1 < timeFrame`, then
/// the usual recursion seeded from that last partial SMA.
List<double> ema(List<double> src, int timeFrame) {
  final out = _filled(src.length);
  final multiplier = _div(2, timeFrame + 1.0);
  for (var i = 0; i < src.length; i++) {
    if (i + 1 < timeFrame) {
      out[i] = _smaAt(src, timeFrame, i);
    } else if (i == 0) {
      out[i] = src[0];
    } else {
      final prev = out[i - 1];
      out[i] = (src[i] - prev) * multiplier + prev;
    }
  }
  return out;
}

/// ta4j `WMAIndicator`.
List<double> wma(List<double> src, int timeFrame) {
  final out = _filled(src.length);
  for (var index = 0; index < src.length; index++) {
    if (index == 0) {
      out[0] = src[0];
      continue;
    }
    var value = 0.0;
    if (index - timeFrame < 0) {
      for (var i = index + 1; i > 0; i--) {
        value += i * src[i - 1];
      }
      out[index] = _div(value, ((index + 1) * (index + 2) ~/ 2).toDouble());
      continue;
    }
    var actual = index;
    for (var i = timeFrame; i > 0; i--) {
      value += i * src[actual];
      actual--;
    }
    out[index] = _div(value, (timeFrame * (timeFrame + 1) ~/ 2).toDouble());
  }
  return out;
}

/// ta4j `VarianceIndicator` (population variance around the partial SMA).
List<double> variance(List<double> src, int timeFrame) {
  final out = _filled(src.length);
  for (var index = 0; index < src.length; index++) {
    final start = math.max(0, index - timeFrame + 1);
    final average = _smaAt(src, timeFrame, index);
    var sum = 0.0;
    for (var i = start; i <= index; i++) {
      final d = src[i] - average;
      sum += d * d;
    }
    out[index] = _div(sum, (index - start + 1).toDouble());
  }
  return out;
}

/// ta4j `StandardDeviationIndicator`.
List<double> stdDev(List<double> src, int timeFrame) => [
  for (final v in variance(src, timeFrame)) math.sqrt(v),
];

/// Sum of the up-moves (or down-moves) inside the window; ta4j
/// `CumulatedGainsIndicator` / `CumulatedLossesIndicator`.
List<double> _cumulated(
  List<double> src,
  int timeFrame, {
  required bool gains,
}) {
  final out = _filled(src.length);
  for (var index = 0; index < src.length; index++) {
    var sum = 0.0;
    for (var i = math.max(1, index - timeFrame + 1); i <= index; i++) {
      if (gains) {
        if (src[i] > src[i - 1]) sum += src[i] - src[i - 1];
      } else {
        if (src[i] < src[i - 1]) sum += src[i - 1] - src[i];
      }
    }
    out[index] = sum;
  }
  return out;
}

/// Wilder's smoothing (TradingView's `rma`): the plain average of what there
/// is until the window is full, then `prev + (x - prev) / timeFrame`.
List<double> rma(List<double> src, int timeFrame) {
  final out = _filled(src.length);
  var sum = 0.0;
  for (var i = 0; i < src.length; i++) {
    if (i < timeFrame) {
      sum += src[i];
      out[i] = sum / (i + 1);
    } else {
      out[i] = _div(
        out[i - 1] * (timeFrame - 1) + src[i],
        timeFrame.toDouble(),
      );
    }
  }
  return out;
}

/// Wilder's RSI: average gain and loss smoothed with [rma], seeded with the
/// plain average of the first [timeFrame] changes. A series that has not
/// moved at all reads 50; one with no losses reads 100.
List<double> rsi(List<double> src, int timeFrame) {
  final n = src.length;
  final out = _filled(n);
  if (n == 0) return out;
  final gains = <double>[], losses = <double>[];
  for (var i = 1; i < n; i++) {
    final change = src[i] - src[i - 1];
    gains.add(change > 0 ? change : 0);
    losses.add(change < 0 ? -change : 0);
  }
  final avgGain = rma(gains, timeFrame), avgLoss = rma(losses, timeFrame);
  out[0] = 50;
  for (var i = 1; i < n; i++) {
    final gain = avgGain[i - 1], loss = avgLoss[i - 1];
    if (loss == 0) {
      out[i] = gain == 0 ? 50 : 100;
    } else {
      out[i] = 100 - _div(100, 1 + _div(gain, loss));
    }
  }
  return out;
}

/// ta4j `MACDIndicator`: EMA(short) − EMA(long). ta4j throws when
/// `shortTimeFrame > longTimeFrame`; here that gives an all-NaN series.
List<double> macd(List<double> src, int shortTimeFrame, int longTimeFrame) {
  if (shortTimeFrame > longTimeFrame) return _filled(src.length);
  return _zip(
    ema(src, shortTimeFrame),
    ema(src, longTimeFrame),
    (a, b) => a - b,
  );
}

/// Bollinger bands the way the app builds them: SMA middle, ± k standard
/// deviations of the same window.
({List<double> middle, List<double> upper, List<double> lower}) bollinger(
  List<double> src,
  int timeFrame, {
  double k = 2,
}) {
  final middle = sma(src, timeFrame);
  final sd = stdDev(src, timeFrame);
  return (
    middle: middle,
    upper: _zip(middle, sd, (m, s) => m + s * k),
    lower: _zip(middle, sd, (m, s) => m - s * k),
  );
}

/// ta4j `CrossIndicator(up, low)` at [index]: `up` is now below `low` and was
/// above it before (skipping back over bars where the two were equal).
bool _cross(List<double> up, List<double> low, int index) {
  var i = index;
  if (i == 0 || up[i] >= low[i]) return false;
  i--;
  if (up[i] > low[i]) return true;
  while (i > 0 && up[i] == low[i]) {
    i--;
  }
  return i != 0 && up[i] > low[i];
}

/// ta4j `CrossedUpIndicatorRule(first, second)`: [first] crossed above
/// [second] at [index].
bool crossedUp(List<double> first, List<double> second, int index) =>
    _cross(second, first, index);

/// ta4j `CrossedDownIndicatorRule(first, second)`: [first] crossed below
/// [second] at [index].
bool crossedDown(List<double> first, List<double> second, int index) =>
    _cross(first, second, index);

// ---------------------------------------------------------------------------
// Internal helpers
// ---------------------------------------------------------------------------

/// ta4j `HighestValueIndicator`, including its odd fallback when the current
/// value is NaN (it defers to the *lowest* of the preceding, shorter window).
double _highestAt(List<double> src, int timeFrame, int index) {
  if (index < 0) return _nan;
  if (src[index].isNaN && timeFrame != 1) {
    return _lowestAt(src, timeFrame - 1, index - 1);
  }
  final end = math.max(0, index - timeFrame + 1);
  var highest = src[index];
  for (var i = index - 1; i >= end; i--) {
    if (highest < src[i]) highest = src[i];
  }
  return highest;
}

double _lowestAt(List<double> src, int timeFrame, int index) {
  if (index < 0) return _nan;
  if (src[index].isNaN && timeFrame != 1) {
    return _lowestAt(src, timeFrame - 1, index - 1);
  }
  final end = math.max(0, index - timeFrame + 1);
  var lowest = src[index];
  for (var i = index - 1; i >= end; i--) {
    if (lowest > src[i]) lowest = src[i];
  }
  return lowest;
}

List<double> _highest(List<double> src, int timeFrame) => [
  for (var i = 0; i < src.length; i++) _highestAt(src, timeFrame, i),
];

List<double> _lowest(List<double> src, int timeFrame) => [
  for (var i = 0; i < src.length; i++) _lowestAt(src, timeFrame, i),
];

List<double> _trueRange(List<Candle> c) {
  return [
    for (var i = 0; i < c.length; i++)
      i == 0
          ? (c[i].high - c[i].low).abs()
          : _max(
              _max(
                (c[i].high - c[i].low).abs(),
                (c[i].high - c[i - 1].close).abs(),
              ),
              (c[i - 1].close - c[i].low).abs(),
            ),
  ];
}

/// Average true range: Wilder's smoothing of the true range.
List<double> atr(List<Candle> c, int timeFrame) =>
    rma(_trueRange(c), timeFrame);

/// Wilder's directional movement: the part of today's range that lies above
/// yesterday's high ([up]) or below yesterday's low, whichever is larger.
List<double> _directionalMovement(List<Candle> c, {required bool up}) => [
  for (var i = 0; i < c.length; i++)
    if (i == 0)
      0
    else
      () {
        final upMove = c[i].high - c[i - 1].high;
        final downMove = c[i - 1].low - c[i].low;
        if (up) return upMove > downMove && upMove > 0 ? upMove : 0.0;
        return downMove > upMove && downMove > 0 ? downMove : 0.0;
      }(),
];

/// Where the close sits in the candle's range, −1 (at the low) to +1 (at the
/// high). A candle with no range counts as 0, so it adds no money flow.
List<double> _closeLocationValue(List<Candle> c) => [
  for (final x in c)
    x.high == x.low
        ? 0
        : _div((x.close - x.low) - (x.high - x.close), x.high - x.low),
];

List<double> _roc(List<double> src, int timeFrame) {
  return [
    for (var i = 0; i < src.length; i++)
      _div(
            src[i] - src[math.max(i - timeFrame, 0)],
            src[math.max(i - timeFrame, 0)],
          ) *
          100,
  ];
}

List<double> _vwap(List<Candle> c, int timeFrame) {
  final tp = typicalPrices(c);
  final out = _filled(c.length);
  for (var index = 0; index < c.length; index++) {
    if (index <= 0) {
      out[index] = tp[index];
      continue;
    }
    var tpv = 0.0, vol = 0.0;
    for (var i = math.max(0, index - timeFrame + 1); i <= index; i++) {
      tpv += tp[i] * c[i].volume;
      vol += c[i].volume;
    }
    out[index] = _div(tpv, vol);
  }
  return out;
}

// ---------------------------------------------------------------------------
// Pivot points
// ---------------------------------------------------------------------------

int _dayOfYear(DateTime d) =>
    DateTime.utc(
      d.year,
      d.month,
      d.day,
    ).difference(DateTime.utc(d.year)).inDays +
    1;

/// ISO-8601 week of week-based year.
int _isoWeek(DateTime d) {
  final thursday = DateTime.utc(d.year, d.month, d.day + 4 - d.weekday);
  return (_dayOfYear(thursday) - 1) ~/ 7 + 1;
}

DateTime _utc(int epochSeconds) =>
    DateTime.fromMillisecondsSinceEpoch(epochSeconds * 1000, isUtc: true);

class _PrevPeriod {
  final double high, low, close, open;
  const _PrevPeriod(this.high, this.low, this.close, this.open);
}

/// For every candle, the high/low/close/open of the previous day (or ISO
/// week), found the way ta4j's `PivotPointIndicator.getTicksOfPreviousPeriod`
/// finds it: buckets are keyed by the candle END time's day-of-year / week
/// number, in UTC. `null` where there is no previous period.
List<_PrevPeriod?> _previousPeriods(List<Candle> c, bool weekly) {
  final n = c.length;
  final period = List<int>.filled(n, 0);
  for (var i = 0; i < n; i++) {
    final end = _utc(c[i].endTime);
    period[i] = weekly ? _isoWeek(end) : _dayOfYear(end);
  }
  final out = List<_PrevPeriod?>.filled(n, null);
  for (var orig = 1; orig < n; orig++) {
    var index = orig;
    while (index - 1 >= 0 && period[index - 1] == period[orig]) {
      index--;
    }
    if (index == 0) continue;
    final int previous;
    if (weekly) {
      previous = _isoWeek(_utc(c[orig].endTime - 7 * 86400));
    } else if (index - 1 > 0) {
      // ta4j counts the day number down until it hits the preceding candle's
      // day, so the previous period is simply whatever day that candle is in.
      previous = period[index - 1];
    } else {
      previous = _dayOfYear(_utc(c[orig].endTime - 86400));
    }
    final ticks = <int>[];
    while (index - 1 >= 0 && period[index - 1] == previous) {
      index--;
      ticks.add(index);
    }
    if (ticks.isEmpty) continue;
    // ticks run newest → oldest.
    var high = c[ticks.first].high, low = c[ticks.first].low;
    for (final i in ticks) {
      high = _max(c[i].high, high);
      low = _min(c[i].low, low);
    }
    out[orig] = _PrevPeriod(
      high,
      low,
      c[ticks.first].close,
      c[ticks.last].open,
    );
  }
  return out;
}

List<double> _mapPeriods(
  List<_PrevPeriod?> periods,
  double Function(_PrevPeriod p) f,
) {
  return [for (final p in periods) p == null ? _nan : f(p)];
}

double _pivot(_PrevPeriod p) => (p.high + p.low + p.close) / 3;

double _deMarkPivot(_PrevPeriod p) {
  final double x;
  if (p.close < p.open) {
    x = p.high + 2 * p.low + p.close;
  } else if (p.close > p.open) {
    x = 2 * p.high + p.low + p.close;
  } else {
    x = p.high + p.low + 2 * p.close;
  }
  return x / 4;
}

// ---------------------------------------------------------------------------
// Overlay wiring
// ---------------------------------------------------------------------------

class _Line {
  final List<double> values;
  final int shift;
  const _Line(this.values, [this.shift = 0]);
}

/// Computes the plotted lines of one overlay.
///
/// Returns one [TaLine] per entry of that kind's `OverlayDef.lines`, in the
/// same order, each with `values.length == candles.length`; `null` marks a
/// value ta4j reports as NaN or that the Android app does not draw. [params]
/// follow `OverlayDef.params` (missing trailing entries fall back to the
/// defaults). [weeklyPivots] selects ta4j `TimeLevel.WEEK` instead of `DAY`
/// for the pivot-point kinds. Never throws: bad or short input gives lines of
/// nulls.
List<TaLine> computeOverlay(
  OverlayKind kind,
  List<Candle> candles,
  List<double> params, {
  required bool weeklyPivots,
}) {
  final def = overlayDefByKind[kind];
  final lineCount = def?.lines.length ?? 1;
  final n = candles.length;
  try {
    double p(int i) => i < params.length ? params[i] : def!.params[i].value;
    final lines = _compute(kind, candles, p, weeklyPivots);
    if (lines.length == lineCount) {
      return [
        for (final l in lines)
          TaLine([
            for (final v in l.values) v.isFinite ? v : null,
          ], shift: l.shift),
      ];
    }
  } catch (_) {
    // ta4j throws here too (and the Android app swallows it and draws
    // nothing); fall through to empty lines.
  }
  return List.generate(lineCount, (_) => TaLine(List<double?>.filled(n, null)));
}

List<_Line> _compute(
  OverlayKind kind,
  List<Candle> c,
  double Function(int) p,
  bool weeklyPivots,
) {
  final n = c.length;
  int pi(int i) => p(i).toInt();
  List<double> close() => closePrices(c);
  List<_Line> one(List<double> v) => [_Line(v)];

  switch (kind) {
    case OverlayKind.volumeBars:
      return one(volumes(c));

    case OverlayKind.averageDirectionalIndex:
      final tf = pi(0);
      final range = atr(c, tf);
      final up = rma(_directionalMovement(c, up: true), tf);
      final down = rma(_directionalMovement(c, up: false), tf);
      // a market that has not moved has no direction: 0, not NaN
      double di(double dm, double tr) => tr == 0 ? 0 : _div(dm, tr) * 100;
      final plus = _zip(up, range, di), minus = _zip(down, range, di);
      final dx = _zip(
        plus,
        minus,
        (p, m) => p + m == 0 ? 0 : _div((p - m).abs(), p + m) * 100,
      );
      return [_Line(rma(dx, tf)), _Line(minus), _Line(plus)];

    case OverlayKind.accumulationDistribution:
      final clv = _closeLocationValue(c);
      final out = _filled(n);
      for (var i = 0; i < n; i++) {
        out[i] = i == 0 ? 0 : clv[i] * c[i].volume + out[i - 1];
      }
      return one(out);

    case OverlayKind.awesomeOscillator:
      final src = [for (final x in c) (x.high + x.low) / 2];
      return one(_zip(sma(src, pi(0)), sma(src, pi(1)), (a, b) => a - b));

    case OverlayKind.aroonUpDown:
      final tf = pi(0);
      return [_Line(_aroon(c, tf, up: true)), _Line(_aroon(c, tf, up: false))];

    case OverlayKind.aroonOscillator:
      final tf = pi(0);
      return one(
        _zip(
          _aroon(c, tf, up: true),
          _aroon(c, tf, up: false),
          (a, b) => a - b,
        ),
      );

    case OverlayKind.chaikinMoneyFlow:
      final tf = pi(0);
      final clv = _closeLocationValue(c);
      final out = _filled(n);
      for (var index = 0; index < n; index++) {
        var flow = 0.0, vol = 0.0;
        for (var i = math.max(0, index - tf + 1); i <= index; i++) {
          flow += clv[i] * c[i].volume;
          vol += c[i].volume;
        }
        out[index] = _div(flow, vol);
      }
      return one(out);

    case OverlayKind.chandeMomentumOscillator:
      final src = close();
      final gains = _cumulated(src, pi(0), gains: true);
      final losses = _cumulated(src, pi(0), gains: false);
      return one(_zip(gains, losses, (g, l) => _div(g - l, g + l) * 100));

    case OverlayKind.cci:
      final tf = pi(0);
      final tp = typicalPrices(c);
      final out = _filled(n);
      for (var index = 0; index < n; index++) {
        final start = math.max(0, index - tf + 1);
        final average = _smaAt(tp, tf, index);
        var deviations = 0.0;
        for (var i = start; i <= index; i++) {
          deviations += (tp[i] - average).abs();
        }
        final meanDeviation = _div(deviations, (index - start + 1).toDouble());
        out[index] = meanDeviation == 0
            ? 0
            : _div(tp[index] - average, meanDeviation * 0.015);
      }
      return one(out);

    case OverlayKind.coppockCurve:
      final src = close();
      return one(
        wma(_zip(_roc(src, pi(0)), _roc(src, pi(1)), (a, b) => a + b), pi(2)),
      );

    case OverlayKind.dpo:
      final tf = pi(0);
      final src = close();
      final average = sma(src, tf);
      final shift = tf ~/ 2 + 1;
      // The app plots 0 until the shifted SMA exists.
      return one([
        for (var i = 0; i < n; i++) i < shift ? 0 : src[i] - average[i - shift],
      ]);

    case OverlayKind.fisherTransform:
      return one(_fisher(c, pi(0)));

    case OverlayKind.massIndex:
      final emaTf = pi(0), window = pi(1);
      final range = [for (final x in c) x.high - x.low];
      final single = ema(range, emaTf);
      final dbl = ema(single, emaTf);
      final out = _filled(n);
      for (var index = 0; index < n; index++) {
        var sum = 0.0;
        for (var i = math.max(0, index - window + 1); i <= index; i++) {
          sum += _div(single[i], dbl[i]);
        }
        out[index] = sum;
      }
      return one(out);

    case OverlayKind.randomWalkIndex:
      return [
        _Line(_randomWalk(c, pi(0), high: true)),
        _Line(_randomWalk(c, pi(1), high: false)),
      ];

    case OverlayKind.ppo:
      final shortTf = pi(0), longTf = pi(1);
      if (shortTf > longTf) throw ArgumentError('short > long');
      final src = close();
      final ppo = _zip(
        ema(src, shortTf),
        ema(src, longTf),
        (s, l) => _div(s - l, l) * 100,
      );
      return [_Line(ppo), _Line(ema(ppo, pi(2)))];

    case OverlayKind.stochasticOscillator:
      final tf = pi(0);
      final hh = _highest(highPrices(c), tf);
      final ll = _lowest(lowPrices(c), tf);
      final k = [
        for (var i = 0; i < n; i++)
          _div(c[i].close - ll[i], hh[i] - ll[i]) * 100,
      ];
      return [_Line(k), _Line(sma(k, pi(1)))];

    case OverlayKind.rateOfChange:
      return one(_roc(close(), pi(0)));

    case OverlayKind.rsi:
      return one(rsi(close(), pi(0)));

    case OverlayKind.williamsR:
      final tf = pi(0);
      final hh = _highest(highPrices(c), tf);
      final ll = _lowest(lowPrices(c), tf);
      return one([
        for (var i = 0; i < n; i++)
          _div(hh[i] - c[i].close, hh[i] - ll[i]) * -100,
      ]);

    case OverlayKind.ulcerIndex:
      final tf = pi(0);
      final src = close();
      final highest = _highest(src, tf);
      final out = _filled(n);
      for (var index = 0; index < n; index++) {
        final start = math.max(0, index - tf + 1);
        var squared = 0.0;
        for (var i = start; i <= index; i++) {
          final drawdown = _div(src[i] - highest[i], highest[i]) * 100;
          squared += drawdown * drawdown;
        }
        out[index] = math.sqrt(_div(squared, (index - start + 1).toDouble()));
      }
      return one(out);

    case OverlayKind.positiveVolume:
      return one(_volumeIndex(c, positive: true));

    case OverlayKind.negativeVolume:
      return one(_volumeIndex(c, positive: false));

    case OverlayKind.periodicalGrowthRate:
      final tf = pi(0);
      final src = close();
      final out = _filled(n);
      final fullTimeframes = (n / tf).floorToDouble();
      for (var index = 0; index < n; index++) {
        final partial = (index % tf) / tf;
        final held = partial == 0 ? 1.0 : partial;
        if (index >= tf && index / tf < fullTimeframes) {
          final moving = src[index - tf];
          final simple = _div(src[index] - moving, moving);
          out[index] = math.pow(1 + simple, 1 / held).toDouble() - 1;
        }
      }
      return one(out);

    case OverlayKind.macd:
      final shortTf = pi(0), longTf = pi(1);
      if (shortTf > longTf) throw ArgumentError('short > long');
      final line = macd(close(), shortTf, longTf);
      final signal = ema(line, 9);
      return [
        _Line(line),
        _Line(signal),
        _Line(_zip(line, signal, (a, b) => a - b)),
      ];

    case OverlayKind.onBalanceVolume:
      final out = _filled(n);
      for (var i = 0; i < n; i++) {
        if (i == 0) {
          out[i] = 0;
        } else if (c[i - 1].close > c[i].close) {
          out[i] = out[i - 1] - c[i].volume;
        } else if (c[i - 1].close < c[i].close) {
          out[i] = out[i - 1] + c[i].volume;
        } else {
          out[i] = out[i - 1];
        }
      }
      return one(out);

    case OverlayKind.ravi:
      final src = close();
      return one(
        _zip(sma(src, pi(0)), sma(src, pi(1)), (s, l) => _div(s - l, l) * 100),
      );

    case OverlayKind.trailingStopLoss:
      // TrailingStopLossIndicator(close, distance, initialStopLossLimit):
      // both are absolute price amounts, truncated to ints by the app.
      final distance = pi(0).toDouble();
      var limit = pi(1).toDouble();
      final out = _filled(n);
      for (var i = 0; i < n; i++) {
        if (c[i].close > limit + distance) limit = c[i].close - distance;
        out[i] = limit;
      }
      return one(out);

    case OverlayKind.simpleLinearRegression:
      final tf = pi(0);
      final src = close();
      final out = _filled(n);
      for (var index = 0; index < n; index++) {
        final start = math.max(0, index - tf + 1);
        final count = index - start + 1;
        if (count < 2) continue;
        var sumX = 0.0, sumY = 0.0;
        for (var i = start; i <= index; i++) {
          sumX += i;
          sumY += src[i];
        }
        final xBar = sumX / count, yBar = sumY / count;
        var xx = 0.0, xy = 0.0;
        for (var i = start; i <= index; i++) {
          final dx = i - xBar;
          xx += dx * dx;
          xy += dx * (src[i] - yBar);
        }
        final slope = _div(xy, xx);
        out[index] = slope * index + (yBar - slope * xBar);
      }
      return one(out);

    case OverlayKind.standardDeviation:
      return one(stdDev(close(), pi(0)));

    case OverlayKind.standardError:
      final tf = pi(0);
      final sd = stdDev(close(), tf);
      return one([
        for (var i = 0; i < n; i++)
          _div(sd[i], math.sqrt(i - math.max(0, i - tf + 1) + 1)),
      ]);

    case OverlayKind.variance:
      return one(variance(close(), pi(0)));

    case OverlayKind.pivotPoint:
      final periods = _previousPeriods(c, weeklyPivots);
      return [
        _Line(_mapPeriods(periods, _pivot)),
        _Line(_mapPeriods(periods, (p) => 2 * _pivot(p) - p.low)),
        _Line(_mapPeriods(periods, (p) => _pivot(p) + (p.high - p.low))),
        _Line(_mapPeriods(periods, (p) => p.high + 2 * (_pivot(p) - p.low))),
        _Line(_mapPeriods(periods, (p) => 2 * _pivot(p) - p.high)),
        _Line(_mapPeriods(periods, (p) => _pivot(p) - (p.high - p.low))),
        _Line(_mapPeriods(periods, (p) => p.low - 2 * (p.high - _pivot(p)))),
      ];

    case OverlayKind.deMarkPivotPoint:
      final periods = _previousPeriods(c, weeklyPivots);
      return [
        _Line(_mapPeriods(periods, _deMarkPivot)),
        _Line(_mapPeriods(periods, (p) => _deMarkPivot(p) * 4 / 2 - p.low)),
        _Line(_mapPeriods(periods, (p) => _deMarkPivot(p) * 4 / 2 - p.high)),
      ];

    case OverlayKind.fibonacciReversalResistance:
      return _fibonacci(c, weeklyPivots, 1);

    case OverlayKind.fibonacciReversalSupport:
      return _fibonacci(c, weeklyPivots, -1);

    case OverlayKind.bollingerBands:
      final bands = bollinger(close(), pi(0));
      return [_Line(bands.middle), _Line(bands.upper), _Line(bands.lower)];

    case OverlayKind.bollingerBandWidth:
      final bands = bollinger(close(), pi(0));
      return one([
        for (var i = 0; i < n; i++)
          _div(bands.upper[i] - bands.lower[i], bands.middle[i]) * 100,
      ]);

    case OverlayKind.bollingerBandPercentB:
      final src = close();
      final bands = bollinger(src, pi(0), k: pi(1).toDouble());
      return one([
        for (var i = 0; i < n; i++)
          _div(src[i] - bands.lower[i], bands.upper[i] - bands.lower[i]),
      ]);

    case OverlayKind.chandelierExitLong:
      final tf = pi(0);
      return one(
        _zip(_highest(highPrices(c), tf), atr(c, tf), (h, a) => h - a * p(1)),
      );

    case OverlayKind.chandelierExitShort:
      final tf = pi(0);
      return one(
        _zip(_lowest(lowPrices(c), tf), atr(c, tf), (l, a) => l + a * p(1)),
      );

    case OverlayKind.exponentialMa:
      return one(ema(close(), pi(0)));

    case OverlayKind.exponentialMaRibbon:
      final src = close();
      return [for (var tf = 20; tf <= 55; tf += 5) _Line(ema(src, tf))];

    case OverlayKind.hullMovingAverage:
      final tf = pi(0);
      final src = close();
      final diff = _zip(wma(src, tf ~/ 2), wma(src, tf), (h, o) => h * 2 - o);
      return one(wma(diff, math.sqrt(tf).toInt()));

    case OverlayKind.ichimokuCloud:
      return _ichimoku(c, pi(0), pi(1), pi(2), pi(3));

    case OverlayKind.kaufmanAdaptiveMa:
      final erTf = pi(0);
      final fastest = _div(2, pi(1) + 1.0), slowest = _div(2, pi(2) + 1.0);
      final src = close();
      final out = _filled(n);
      for (var index = 0; index < n; index++) {
        if (index < erTf) {
          out[index] = src[index];
          continue;
        }
        final start = math.max(0, index - erTf);
        final change = (src[index] - src[start]).abs();
        var volatility = 0.0;
        for (var i = start; i < index; i++) {
          volatility += (src[i + 1] - src[i]).abs();
        }
        final er = _div(change, volatility);
        final sc = er * (fastest - slowest) + slowest;
        final prior = out[index - 1];
        out[index] = prior + sc * sc * (src[index] - prior);
      }
      return one(out);

    case OverlayKind.keltnerChannel:
      final tf = pi(0);
      final ratio = pi(1).toDouble();
      final middle = ema(close(), tf);
      final range = atr(c, tf);
      return [
        _Line(middle),
        _Line(_zip(middle, range, (m, a) => m + ratio * a)),
        _Line(_zip(middle, range, (m, a) => m - ratio * a)),
      ];

    case OverlayKind.vwap:
      return one(_vwap(c, pi(0)));

    case OverlayKind.movingVwap:
      final tf = pi(0);
      return one(sma(_vwap(c, tf), tf));

    case OverlayKind.parabolicSar:
      return one(_parabolicSar(c, p(0), p(1)));

    case OverlayKind.simpleMovingAverage:
      return one(sma(close(), pi(0)));

    case OverlayKind.zigZag:
      return one(_zigZag(c, p(0)));

    case OverlayKind.zeroLagEma:
      final tf = pi(0);
      final src = close();
      final k = _div(2, tf + 1.0);
      final lag = (tf - 1) ~/ 2;
      final out = _filled(n);
      for (var i = 0; i < n; i++) {
        if (i + 1 < tf) {
          out[i] = _smaAt(src, tf, i);
        } else if (i == 0) {
          out[i] = src[0];
        } else {
          out[i] = k * (2 * src[i] - src[i - lag]) + (1 - k) * out[i - 1];
        }
      }
      return one(out);

    case OverlayKind.averageTrueRange:
      return one(atr(c, pi(0)));

    case OverlayKind.superTrend:
      return _superTrend(c, pi(0), p(1));

    case OverlayKind.donchianChannel:
      final tf = pi(0);
      final upper = _highest(highPrices(c), tf);
      final lower = _lowest(lowPrices(c), tf);
      return [
        _Line(_zip(upper, lower, (u, l) => (u + l) / 2)),
        _Line(upper),
        _Line(lower),
      ];

    case OverlayKind.moneyFlowIndex:
      final tf = pi(0);
      final tp = typicalPrices(c);
      final out = _filled(n);
      for (var index = 0; index < n; index++) {
        var up = 0.0, down = 0.0;
        for (var i = math.max(1, index - tf + 1); i <= index; i++) {
          final flow = tp[i] * c[i].volume;
          if (tp[i] > tp[i - 1]) {
            up += flow;
          } else if (tp[i] < tp[i - 1]) {
            down += flow;
          }
        }
        out[index] = up + down == 0 ? 50 : _div(up, up + down) * 100;
      }
      return one(out);

    case OverlayKind.stochasticRsi:
      final strength = rsi(close(), pi(0));
      final hh = _highest(strength, pi(1));
      final ll = _lowest(strength, pi(1));
      final k = sma([
        for (var i = 0; i < n; i++)
          hh[i] == ll[i]
              ? 50.0
              : _div(strength[i] - ll[i], hh[i] - ll[i]) * 100,
      ], pi(2));
      return [_Line(k), _Line(sma(k, pi(3)))];
  }
}

/// SuperTrend: a stop that trails the price by [multiplier] average true
/// ranges and flips sides when the close breaks through it. Returned as two
/// lines so each side keeps its own colour: the stop while the trend is up
/// (below the price), then the stop while it is down (above the price).
List<_Line> _superTrend(List<Candle> c, int timeFrame, double multiplier) {
  final n = c.length;
  final range = atr(c, timeFrame);
  final up = _filled(n), down = _filled(n);
  var upper = _nan, lower = _nan;
  var upTrend = true;
  for (var i = 0; i < n; i++) {
    final mid = (c[i].high + c[i].low) / 2;
    final basicUpper = mid + multiplier * range[i];
    final basicLower = mid - multiplier * range[i];
    if (i == 0 || upper.isNaN || lower.isNaN) {
      upper = basicUpper;
      lower = basicLower;
    } else {
      final prevClose = c[i - 1].close;
      // a band only moves towards the price, until the price closes past it
      if (basicUpper < upper || prevClose > upper) upper = basicUpper;
      if (basicLower > lower || prevClose < lower) lower = basicLower;
      if (upTrend && c[i].close < lower) {
        upTrend = false;
      } else if (!upTrend && c[i].close > upper) {
        upTrend = true;
      }
    }
    if (upTrend) {
      up[i] = lower;
    } else {
      down[i] = upper;
    }
  }
  return [_Line(up), _Line(down)];
}

/// Random Walk Index (Poulos): the largest move over the last 2 to
/// [timeFrame] candles, measured in units of what a random walk of that
/// length would be expected to cover (average true range x sqrt(length)).
List<double> _randomWalk(List<Candle> c, int timeFrame, {required bool high}) {
  final n = c.length;
  final out = _filled(n);
  for (var len = 2; len <= math.max(2, timeFrame); len++) {
    final range = atr(c, len);
    final root = math.sqrt(len);
    for (var i = len - 1; i < n; i++) {
      final back = i - len + 1;
      final move = high ? c[i].high - c[back].low : c[back].high - c[i].low;
      final value = _div(move, range[i] * root);
      if (!value.isNaN && (out[i].isNaN || value > out[i])) out[i] = value;
    }
  }
  return out;
}

List<double> _aroon(List<Candle> c, int timeFrame, {required bool up}) {
  final src = up ? highPrices(c) : lowPrices(c);
  final out = _filled(c.length);
  for (var index = 0; index < c.length; index++) {
    if (src[index].isNaN) continue;
    final extreme = up
        ? _highestAt(src, timeFrame + 1, index)
        : _lowestAt(src, timeFrame + 1, index);
    final end = math.max(0, index - timeFrame);
    var ticksSince = 0;
    for (var i = index; i > end; i--) {
      if (src[i] == extreme) break;
      ticksSince++;
    }
    out[index] =
        _div((timeFrame - ticksSince).toDouble(), timeFrame.toDouble()) * 100;
  }
  return out;
}

/// Ehlers' Fisher Transform of the median price: where the price sits in its
/// [timeFrame] high-low range, smoothed (0.33 / 0.67) and passed through
/// `0.5 * ln((1 + x) / (1 - x))`, then averaged with the previous value.
List<double> _fisher(List<Candle> c, int timeFrame) {
  final n = c.length;
  final periodHigh = _highest(highPrices(c), timeFrame);
  final periodLow = _lowest(lowPrices(c), timeFrame);
  final intermediate = _filled(n);
  final out = _filled(n);
  for (var i = 0; i < n; i++) {
    if (i == 0) {
      intermediate[i] = 0;
      out[i] = 0;
      continue;
    }
    final range = periodHigh[i] - periodLow[i];
    final median = (c[i].high + c[i].low) / 2;
    // no range means no position in it: treat as the middle
    final first = range == 0 ? 0.0 : _div(median - periodLow[i], range) - 0.5;
    var value = 0.33 * 2 * first + 0.67 * intermediate[i - 1];
    if (value > 0.999) {
      value = 0.999;
    } else if (value < -0.999) {
      value = -0.999;
    }
    intermediate[i] = value;
    final ext = math.log(_div(1 + value, 1 - value));
    out[i] = (ext + out[i - 1]) / 2;
  }
  return out;
}

List<double> _volumeIndex(List<Candle> c, {required bool positive}) {
  final out = _filled(c.length);
  for (var i = 0; i < c.length; i++) {
    if (i == 0) {
      out[i] = 1000;
      continue;
    }
    final prev = out[i - 1];
    final moved = positive
        ? c[i].volume > c[i - 1].volume
        : c[i].volume < c[i - 1].volume;
    if (moved) {
      final ratio = _div(c[i].close - c[i - 1].close, c[i - 1].close);
      out[i] = prev + ratio * prev;
    } else {
      out[i] = prev;
    }
  }
  return out;
}

/// The app's five Fibonacci series: the pivot itself, then pivot ± factor ×
/// (previous high − low) for factors 0, 0.382, 0.618 and 1 (so "Factor 1"
/// coincides with the pivot).
List<_Line> _fibonacci(List<Candle> c, bool weekly, int sign) {
  final periods = _previousPeriods(c, weekly);
  return [
    _Line(_mapPeriods(periods, _pivot)),
    for (final factor in const [0.0, 0.382, 0.618, 1.0])
      _Line(
        _mapPeriods(
          periods,
          (p) => _pivot(p) + sign * factor * (p.high - p.low),
        ),
      ),
  ];
}

List<_Line> _ichimoku(
  List<Candle> c,
  int conversionPeriod,
  int basePeriod,
  int leadingPeriod,
  int laggingPeriod,
) {
  final n = c.length;
  if (n >= 1 && n <= 51) {
    // The app bails out below 52 candles whatever the periods are.
    return [
      _Line(_filled(n), laggingPeriod),
      _Line(_filled(n), laggingPeriod),
      _Line(_filled(n)),
      _Line(_filled(n)),
      _Line(_filled(n), -laggingPeriod),
    ];
  }
  final highs = highPrices(c), lows = lowPrices(c);
  List<double> midpoint(int tf) =>
      _zip(_highest(highs, tf), _lowest(lows, tf), (h, l) => (h + l) / 2);
  final conversion = midpoint(conversionPeriod);
  final base = midpoint(basePeriod);
  return [
    // Leading spans are drawn laggingPeriod candles ahead.
    _Line(_zip(conversion, base, (a, b) => (a + b) / 2), laggingPeriod),
    _Line(midpoint(leadingPeriod), laggingPeriod),
    _Line(conversion),
    _Line(base),
    // Chikou span: the close, drawn laggingPeriod candles back.
    _Line([
      for (var j = 0; j < n; j++) j >= laggingPeriod ? c[j].close : _nan,
    ], -laggingPeriod),
  ];
}

/// Wilder's Parabolic SAR. The acceleration starts at [start], grows by 0.02
/// each time the trend makes a new extreme, and is capped at [maxA]. The stop
/// is never allowed inside the range of the previous two candles, and on a
/// reversal it jumps to the extreme of the trend that just ended.
List<double> _parabolicSar(List<Candle> c, double start, double maxA) {
  const increment = 0.02;
  final n = c.length;
  final out = _filled(n);
  if (n < 2) return out;
  var upTrend = c[1].close >= c[0].close;
  var sar = upTrend
      ? math.min(c[0].low, c[1].low)
      : math.max(c[0].high, c[1].high);
  var extreme = upTrend
      ? math.max(c[0].high, c[1].high)
      : math.min(c[0].low, c[1].low);
  var acceleration = start;
  out[1] = sar;
  for (var i = 2; i < n; i++) {
    var next = sar + acceleration * (extreme - sar);
    if (upTrend) {
      next = math.min(next, math.min(c[i - 1].low, c[i - 2].low));
      if (c[i].low < next) {
        upTrend = false;
        next = math.max(extreme, c[i].high);
        extreme = c[i].low;
        acceleration = start;
      } else if (c[i].high > extreme) {
        extreme = c[i].high;
        acceleration = math.min(acceleration + increment, maxA);
      }
    } else {
      next = math.max(next, math.max(c[i - 1].high, c[i - 2].high));
      if (c[i].high > next) {
        upTrend = true;
        next = math.min(extreme, c[i].low);
        extreme = c[i].high;
        acceleration = start;
      } else if (c[i].low < extreme) {
        extreme = c[i].low;
        acceleration = math.min(acceleration + increment, maxA);
      }
    }
    sar = next;
    out[i] = sar;
  }
  return out;
}

/// `TechnicalAnalysis.updateZigZag`: NaN everywhere except the swing points
/// (plus the first close and the last, unconfirmed extreme).
List<double> _zigZag(List<Candle> c, double thresholdPercent) {
  final n = c.length;
  final out = _filled(n);
  if (n == 0) return out;
  var swingHigh = false, swingLow = false;
  var observationLow = c[0].close, observationHigh = c[0].close;
  var lowIndex = 0, highIndex = 0;
  out[0] = c[0].close;

  bool reached() =>
      _div(observationHigh - observationLow, observationLow) * 100 >=
      thresholdPercent;

  for (var i = 1; i < n; i++) {
    if (c[i].high > observationHigh) {
      observationHigh = c[i].high;
      highIndex = i;
      if (!swingLow && reached()) {
        out[lowIndex] = observationLow;
        swingHigh = false;
        swingLow = true;
      }
      if (swingLow) observationLow = observationHigh;
    } else if (c[i].low < observationLow) {
      observationLow = c[i].low;
      lowIndex = i;
      if (!swingHigh && reached()) {
        out[highIndex] = observationHigh;
        swingHigh = true;
        swingLow = false;
      }
      if (swingHigh) observationHigh = observationLow;
    }
  }
  if (swingLow) {
    out[highIndex] = observationHigh;
  } else {
    out[lowIndex] = observationLow;
  }
  return out;
}
