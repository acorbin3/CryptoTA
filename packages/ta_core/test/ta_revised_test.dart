// Checks for the indicators that were corrected after the ta4j port (see
// ta_golden_test.dart), the indicators added since, and the backtester.
// Expected values are worked out by hand or come from published examples.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:ta_core/backtester.dart';
import 'package:ta_core/candle.dart';
import 'package:ta_core/indicators.dart';
import 'package:ta_core/overlay_defs.dart';
import 'package:flutter_test/flutter_test.dart';

Candle bar(
  int i, {
  required double open,
  required double high,
  required double low,
  required double close,
  double volume = 1000,
}) => Candle(
  time: 1766188800 + i * 3600,
  period: 3600,
  open: open,
  high: high,
  low: low,
  close: close,
  volume: volume,
);

/// Candles that just carry a closing price, each with a range of 2.
List<Candle> closes(List<double> prices) => [
  for (var i = 0; i < prices.length; i++)
    bar(
      i,
      open: i == 0 ? prices[0] : prices[i - 1],
      high: prices[i] + 1,
      low: prices[i] - 1,
      close: prices[i],
    ),
];

/// A wandering but repeatable market.
List<Candle> market(int n, {int seed = 3}) {
  final rnd = math.Random(seed);
  var price = 100.0;
  final out = <Candle>[];
  for (var i = 0; i < n; i++) {
    final open = price;
    price *= 1 + (rnd.nextDouble() - 0.5) * 0.04 + 0.01 * math.sin(i / 17);
    final high = math.max(open, price) * (1 + rnd.nextDouble() * 0.01);
    final low = math.min(open, price) * (1 - rnd.nextDouble() * 0.01);
    out.add(
      bar(
        i,
        open: open,
        high: high,
        low: low,
        close: price,
        volume: 500 + rnd.nextDouble() * 1000,
      ),
    );
  }
  return out;
}

List<List<double?>> lines(
  OverlayKind kind,
  List<Candle> candles, [
  List<double> params = const [],
]) => [
  for (final l in computeOverlay(kind, candles, params, weeklyPivots: false))
    l.values,
];

void main() {
  group('RSI', () {
    // The worked example from Wilder's method as published by StockCharts.
    const prices = [
      44.34, 44.09, 44.15, 43.61, 44.33, 44.83, 45.10, 45.42, 45.84, 46.08, //
      45.89, 46.03, 45.61, 46.28, 46.28, 46.00, 46.03, 46.41, 46.22, 45.64,
      46.21, 46.25, 45.71, 46.45, 45.78, 45.35, 44.03, 44.18, 44.22, 44.57,
      43.42, 42.66, 43.13,
    ];
    test('matches the published Wilder example', () {
      final r = rsi(prices, 14);
      const expected = {
        14: 70.53, 15: 66.32, 16: 66.55, 17: 69.41, 18: 66.36, 19: 57.97, //
        20: 62.93, 21: 63.26, 22: 56.06, 23: 62.38, 24: 54.71, 25: 50.42,
        26: 39.99, 27: 41.46, 28: 41.87, 29: 45.46, 30: 37.30, 31: 33.08,
        32: 37.77,
      };
      expected.forEach((i, want) {
        // the published table rounds its prices to cents, hence the slack
        expect(r[i], closeTo(want, 0.1), reason: 'index $i');
      });
    });

    test('flat is 50, only gains is 100, only losses is 0', () {
      expect(rsi(List.filled(40, 5.0), 14).every((v) => v == 50), isTrue);
      expect(rsi([for (var i = 0; i < 40; i++) 10.0 + i], 14).last, 100);
      expect(rsi([for (var i = 0; i < 40; i++) 90.0 - i], 14).last, 0);
    });
  });

  group('ATR', () {
    test('equals the true range when the range never changes', () {
      // range 2, no gaps: true range is 2 on every candle, from the first
      final values = atr(closes(List.filled(30, 100.0)), 14);
      for (final v in values) {
        expect(v, closeTo(2, 1e-12));
      }
    });

    test('is Wilder smoothing after a plain-average seed', () {
      final c = [
        for (var i = 0; i < 6; i++)
          bar(i, open: 10, high: 10.0 + i + 1, low: 10, close: 10),
      ];
      // true ranges 1..6; seed = mean(1, 2, 3) = 2, then (prev * 2 + tr) / 3
      final values = atr(c, 3);
      expect(values[0], 1);
      expect(values[1], 1.5);
      expect(values[2], 2);
      expect(values[3], closeTo((2 * 2 + 4) / 3, 1e-12));
      expect(values[4], closeTo((values[3] * 2 + 5) / 3, 1e-12));
      expect(lines(OverlayKind.averageTrueRange, c, [3]).single, values);
    });

    test('feeds Keltner and Chandelier without a filter', () {
      final c = market(120);
      final range = atr(c, 12);
      final middle = ema(closePrices(c), 12);
      final keltner = lines(OverlayKind.keltnerChannel, c, [12, 2]);
      for (var i = 0; i < c.length; i++) {
        expect(keltner[0][i], closeTo(middle[i], 1e-9));
        expect(keltner[1][i], closeTo(middle[i] + 2 * range[i], 1e-9));
        expect(keltner[2][i], closeTo(middle[i] - 2 * range[i], 1e-9));
      }
      final longExit = lines(OverlayKind.chandelierExitLong, c, [22, 3]).single;
      final range22 = atr(c, 22);
      var highest = 0.0;
      for (var i = math.max(0, c.length - 22); i < c.length; i++) {
        highest = math.max(highest, c[i].high);
      }
      expect(longExit.last, closeTo(highest - 3 * range22.last, 1e-9));
    });
  });

  group('ADX', () {
    test('a steady climb is all plus direction and a strong trend', () {
      final c = closes([for (var i = 0; i < 80; i++) 100.0 + i]);
      final adx = lines(OverlayKind.averageDirectionalIndex, c, [14]);
      expect(adx[1].last, 0); // -DI
      expect(adx[2].last!, greaterThan(40)); // +DI
      expect(adx[0].last!, greaterThan(90));
      for (final line in adx) {
        for (final v in line) {
          expect(v! >= 0 && v <= 100, isTrue);
        }
      }
    });

    test('a market that never moves reads zero, not blank', () {
      final flat = [
        for (var i = 0; i < 40; i++) bar(i, open: 5, high: 5, low: 5, close: 5),
      ];
      for (final line in lines(OverlayKind.averageDirectionalIndex, flat)) {
        expect(line.every((v) => v == 0), isTrue);
      }
    });
  });

  group('money flow', () {
    final c = market(60);
    // one candle with no range in the middle
    final withFlat = [...c]
      ..[20] = bar(20, open: 100, high: 100, low: 100, close: 100);

    test('a candle with no range does not blank Accumulation/Distribution', () {
      final ad = lines(OverlayKind.accumulationDistribution, withFlat).single;
      expect(ad.every((v) => v != null), isTrue);
      expect(ad[20], ad[19]); // it adds nothing
    });

    test('nor Chaikin Money Flow', () {
      final cmf = lines(OverlayKind.chaikinMoneyFlow, withFlat).single;
      expect(cmf.every((v) => v != null), isTrue);
    });

    test('Accumulation/Distribution by hand', () {
      final three = [
        bar(0, open: 10, high: 12, low: 8, close: 11, volume: 100),
        bar(1, open: 11, high: 14, low: 10, close: 14, volume: 200), // clv 1
        bar(2, open: 14, high: 14, low: 10, close: 11, volume: 400), // -0.5
      ];
      expect(lines(OverlayKind.accumulationDistribution, three).single, [
        0,
        200,
        0,
      ]);
    });
  });

  group('Fisher Transform', () {
    test('is positive at the top of the range and negative at the bottom', () {
      final up = closes([for (var i = 0; i < 40; i++) 100.0 + i]);
      final down = closes([for (var i = 0; i < 40; i++) 200.0 - i]);
      expect(
        lines(OverlayKind.fisherTransform, up).single.last!,
        greaterThan(1),
      );
      expect(
        lines(OverlayKind.fisherTransform, down).single.last!,
        lessThan(-1),
      );
    });

    test('first step by hand', () {
      // 9-candle range at index 1 runs from 9 (low of candle 0) to 14;
      // the median price 12.5 sits 0.7 of the way up: 0.7 - 0.5 = 0.2
      final c = [
        bar(0, open: 10, high: 11, low: 9, close: 10),
        bar(1, open: 10, high: 14, low: 11, close: 13),
      ];
      const x = 0.33 * 2 * 0.2;
      final want = math.log((1 + x) / (1 - x)) / 2;
      expect(
        lines(OverlayKind.fisherTransform, c, [9]).single[1],
        closeTo(want, 1e-12),
      );
    });

    test('does not depend on the price level', () {
      final c = market(80);
      final shifted = [
        for (final x in c)
          bar(
            0,
            open: x.open + 5000,
            high: x.high + 5000,
            low: x.low + 5000,
            close: x.close + 5000,
          ),
      ];
      final a = lines(OverlayKind.fisherTransform, c).single;
      final b = lines(OverlayKind.fisherTransform, shifted).single;
      for (var i = 0; i < a.length; i++) {
        expect(b[i], closeTo(a[i]!, 1e-6));
      }
    });
  });

  group('Parabolic SAR', () {
    final c = market(300);
    final sar = lines(OverlayKind.parabolicSar, c, [0.02, 0.2]).single;

    test('never sits inside a candle it has not just been hit by', () {
      var below = 0, above = 0;
      for (var i = 2; i < c.length; i++) {
        final v = sar[i]!;
        if (v <= c[i].low) {
          below++;
        } else if (v >= c[i].high) {
          above++;
        } else {
          fail('SAR $v inside candle $i (${c[i].low} to ${c[i].high})');
        }
      }
      expect(below, greaterThan(0));
      expect(above, greaterThan(0));
    });

    test('stays clear of the previous two candles while a trend runs', () {
      for (var i = 3; i < c.length; i++) {
        final v = sar[i]!, prev = sar[i - 1]!;
        final upNow = v <= c[i].low, upBefore = prev <= c[i - 1].low;
        if (upNow && upBefore) {
          expect(v <= math.min(c[i - 1].low, c[i - 2].low) + 1e-9, isTrue);
        } else if (!upNow && !upBefore) {
          expect(v >= math.max(c[i - 1].high, c[i - 2].high) - 1e-9, isTrue);
        }
      }
    });

    test('a steady climb keeps the stop under the lows and rising', () {
      final up = closes([for (var i = 0; i < 40; i++) 100.0 + i * 2]);
      final s = lines(OverlayKind.parabolicSar, up, [0.02, 0.2]).single;
      for (var i = 2; i < up.length; i++) {
        expect(s[i]! < up[i].low, isTrue);
        expect(s[i]! >= s[i - 1]!, isTrue);
      }
    });
  });

  test('Ichimoku lagging line is the close, drawn back by its own period', () {
    final c = market(120);
    for (final lagging in [26.0, 10.0]) {
      final all = computeOverlay(OverlayKind.ichimokuCloud, c, [
        9,
        26,
        52,
        lagging,
      ], weeklyPivots: false);
      final chikou = all[4];
      expect(chikou.shift, -lagging.toInt());
      for (var j = lagging.toInt(); j < c.length; j++) {
        expect(chikou.values[j], c[j].close);
      }
    }
  });

  group('wiring', () {
    final c = market(150);

    test('Coppock Curve uses all three settings', () {
      final base = lines(OverlayKind.coppockCurve, c, [14, 11, 10]).single;
      expect(
        lines(OverlayKind.coppockCurve, c, [14, 5, 10]).single.last,
        isNot(base.last),
      );
      expect(
        lines(OverlayKind.coppockCurve, c, [14, 11, 4]).single.last,
        isNot(base.last),
      );
    });

    test('Mass Index sums over its own window', () {
      // identical ranges: EMA / EMA-of-EMA is 1, so the sum is the window
      final even = closes(List.filled(60, 100.0));
      expect(
        lines(OverlayKind.massIndex, even, [9, 25]).single.last,
        closeTo(25, 1e-9),
      );
      expect(
        lines(OverlayKind.massIndex, even, [9, 10]).single.last,
        closeTo(10, 1e-9),
      );
    });

    test('Awesome Oscillator reads the median price, not the close', () {
      // closes never move; the highs (so the medians) climb
      final drift = [
        for (var i = 0; i < 60; i++)
          bar(i, open: 100, high: 101.0 + i, low: 99, close: 100),
      ];
      final ao = lines(OverlayKind.awesomeOscillator, drift, [5, 34]).single;
      // median rises 0.5 a candle: SMA5 leads SMA34 by 14.5 candles of it
      expect(ao.last, closeTo(7.25, 1e-9));
    });

    test('Random Walk Index: a straight climb outruns a random walk', () {
      final up = closes([for (var i = 0; i < 60; i++) 100.0 + i * 3]);
      final rwi = lines(OverlayKind.randomWalkIndex, up, [9, 9]);
      expect(rwi[0].last!, greaterThan(1.5));
      expect(rwi[1].last!, lessThan(0.5));
      // by hand for the 2-candle window: (high - low before) / (ATR2 * sqrt 2)
      final c2 = up.sublist(0, 3);
      final two = lines(OverlayKind.randomWalkIndex, c2, [2, 2]);
      final range = atr(c2, 2);
      expect(
        two[0][2],
        closeTo((c2[2].high - c2[1].low) / (range[2] * math.sqrt(2)), 1e-12),
      );
    });
  });

  group('new indicators', () {
    final c = market(300);

    test('Donchian Channel by hand', () {
      final four = [
        bar(0, open: 10, high: 12, low: 9, close: 11),
        bar(1, open: 11, high: 15, low: 10, close: 14),
        bar(2, open: 14, high: 14, low: 8, close: 9),
        bar(3, open: 9, high: 11, low: 7, close: 10),
      ];
      final d = lines(OverlayKind.donchianChannel, four, [3]);
      expect(d[1], [12, 15, 15, 15]);
      expect(d[2], [9, 9, 8, 7]);
      expect(d[0], [10.5, 12, 11.5, 11]);
    });

    test('Money Flow Index: 100 when every candle rises, 0 when all fall', () {
      final up = closes([for (var i = 0; i < 30; i++) 100.0 + i]);
      final down = closes([for (var i = 0; i < 30; i++) 100.0 - i]);
      expect(lines(OverlayKind.moneyFlowIndex, up).single.last, 100);
      expect(lines(OverlayKind.moneyFlowIndex, down).single.last, 0);
    });

    test('Money Flow Index by hand', () {
      // typical prices 10, 11, 10, 12 with volumes 1, 2, 3, 4
      final four = [
        for (final (i, tp) in [10.0, 11.0, 10.0, 12.0].indexed)
          bar(i, open: tp, high: tp, low: tp, close: tp, volume: i + 1.0),
      ];
      // up flow 11*2 + 12*4 = 70, down flow 10*3 = 30
      expect(
        lines(OverlayKind.moneyFlowIndex, four, [14]).single.last,
        closeTo(70, 1e-9),
      );
    });

    test('Stochastic RSI stays within 0 to 100 and D trails K', () {
      final s = lines(OverlayKind.stochasticRsi, c);
      for (final line in s) {
        for (final v in line) {
          expect(v! >= 0 && v <= 100, isTrue);
        }
      }
      final k = s[0], d = s[1];
      expect(d.last, closeTo((k[299]! + k[298]! + k[297]!) / 3, 1e-9));
    });

    test(
      'SuperTrend is one stop at a time, on the right side of the close',
      () {
        final st = lines(OverlayKind.superTrend, c, [10, 3]);
        var ups = 0, downs = 0;
        for (var i = 0; i < c.length; i++) {
          final up = st[0][i], down = st[1][i];
          expect((up == null) != (down == null), isTrue, reason: 'candle $i');
          if (up != null) {
            ups++;
            expect(up <= c[i].close, isTrue, reason: 'candle $i');
            // the stop only ratchets up while the trend holds
            if (i > 0 && st[0][i - 1] != null) {
              expect(up >= st[0][i - 1]!, isTrue);
            }
          } else {
            downs++;
            expect(down! >= c[i].close, isTrue, reason: 'candle $i');
            if (i > 0 && st[1][i - 1] != null) {
              expect(down <= st[1][i - 1]!, isTrue);
            }
          }
        }
        expect(ups, greaterThan(0));
        expect(downs, greaterThan(0));
      },
    );
  });

  group('backtests', () {
    final golden =
        jsonDecode(File('test/golden/ta_golden.json').readAsStringSync())
            as Map<String, dynamic>;
    final sets = <String, List<Candle>>{
      'wandering': market(600),
      for (final f in (golden['fixtures'] as List).cast<Map<String, dynamic>>())
        f['name'] as String: [
          for (final c in f['candles'] as List)
            Candle(
              time: c['time'] as int,
              period: c['period'] as int,
              open: (c['open'] as num).toDouble(),
              high: (c['high'] as num).toDouble(),
              low: (c['low'] as num).toDouble(),
              close: (c['close'] as num).toDouble(),
              volume: (c['volume'] as num).toDouble(),
            ),
        ],
    };

    /// The result rebuilt from nothing but the trade list: fills at the
    /// open, the fee on both sides, an open trade valued at the last close.
    double replay(List<Candle> c, BacktestResult r, double feePercent) {
      final keep = 1 - feePercent / 100;
      var cash = 1.0;
      for (final (entry, exit) in r.trades) {
        final sold = exit == null ? c.last.close : c[exit].open * keep;
        cash *= keep * sold / c[entry].open;
      }
      return (cash - 1) * 100;
    }

    sets.forEach((name, c) {
      test('$name: profit follows from next-open fills and the fee', () {
        var traded = 0;
        for (final fee in [0.0, 0.1, 1.0]) {
          final results = runAllBacktests(c, feePercent: fee);
          expect(results.length, 6);
          for (final r in results) {
            traded += r.trades.length;
            expect(
              r.profitPercent,
              closeTo(replay(c, r, fee), 1e-6),
              reason: '${r.presetName} fee $fee',
            );
            expect(r.tradeCount, r.trades.length);
            expect(r.maxDrawdownPercent >= 0, isTrue);
            expect(
              r.buyHoldPercent,
              closeTo(
                (c.last.close / c.first.close * (1 - fee / 100) - 1) * 100,
                1e-9,
              ),
            );
          }
        }
        expect(traded, greaterThan(0));
      });

      test('$name: fees never help and do not move the trades', () {
        final free = {for (final r in runAllBacktests(c)) r.presetName: r};
        for (final r in runAllBacktests(c, feePercent: 0.5)) {
          final f = free[r.presetName]!;
          // the stop-loss preset reads its entry price, not the fee
          expect(r.trades, f.trades, reason: r.presetName);
          if (r.trades.isEmpty) {
            expect(r.profitPercent, 0);
          } else {
            expect(r.profitPercent, lessThan(f.profitPercent));
          }
        }
      });

      test('$name: nothing trades before its indicators have warmed up', () {
        const firstFill = {
          'RSI 30/70': 16,
          'SMA 9/26 crossover': 27,
          'EMA 12/26 crossover': 27,
          'MACD signal cross': 36,
          'Bollinger bounce': 21,
          'SMA cross + 5% stop loss': 27,
        };
        for (final r in runAllBacktests(c)) {
          for (final (entry, exit) in r.trades) {
            expect(
              entry >= firstFill[r.presetName]!,
              isTrue,
              reason: r.presetName,
            );
            if (exit != null) expect(exit > entry, isTrue);
          }
        }
      });
    });

    test('a signal fills on the next candle, at its open', () {
      // flat, a dip that drags the 9-average under the 26, then a jump that
      // carries it back over on candle 41
      final prices = [
        for (var i = 0; i < 60; i++) i < 30 ? 100.0 : (i < 41 ? 90.0 : 130.0),
      ];
      final c = closes(prices);
      final fast = sma(prices, 9), slow = sma(prices, 26);
      final signal = [
        for (var i = 26; i < 60; i++)
          if (crossedUp(fast, slow, i)) i,
      ].first;
      final r = runAllBacktests(
        c,
      ).firstWhere((r) => r.presetName == 'SMA 9/26 crossover');
      expect(r.trades, [(signal + 1, null)]);
      // bought at candle (signal + 1)'s open, held to the last close of 130
      expect(
        r.profitPercent,
        closeTo((130 / c[signal + 1].open - 1) * 100, 1e-9),
      );
    });
  });
}
