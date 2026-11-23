// Checks the Dart TA port against values dumped from the Android app's
// vendored ta4j by app/src/test/.../GoldenDumpTest.kt.
//
// Regenerate the fixture from the repo root with:
//   ./gradlew :app:testDebugUnitTest --tests '*GoldenDumpTest*'
import 'dart:convert';
import 'dart:io';

import 'package:cryptota/ta/backtester.dart';
import 'package:cryptota/ta/candle.dart';
import 'package:cryptota/ta/indicators.dart';
import 'package:cryptota/ta/overlay_defs.dart';
import 'package:flutter_test/flutter_test.dart';

/// ta4j works in 32-digit decimals, Dart in doubles: agreement should be far
/// tighter than this. The absolute floor only covers values that are an exact
/// zero on one side and rounding dust on the other.
const double relativeTolerance = 1e-6;
const double absoluteFloor = 1e-9;

bool close(double a, double b) {
  final diff = (a - b).abs();
  if (diff <= absoluteFloor) return true;
  final scale = a.abs() > b.abs() ? a.abs() : b.abs();
  return diff <= relativeTolerance * scale;
}

List<Candle> candlesOf(Map<String, dynamic> fixture) => [
      for (final c in fixture['candles'] as List)
        Candle(
          time: c['time'] as int,
          period: c['period'] as int,
          open: (c['open'] as num).toDouble(),
          high: (c['high'] as num).toDouble(),
          low: (c['low'] as num).toDouble(),
          close: (c['close'] as num).toDouble(),
          volume: (c['volume'] as num).toDouble(),
        )
    ];

List<double> paramsOf(Map<String, dynamic> overlay) =>
    [for (final p in overlay['params'] as List) (p as num).toDouble()];

Candle candle(int i,
        {double open = 100,
        double high = 101,
        double low = 99,
        double close = 100,
        double volume = 1000}) =>
    Candle(
        time: 1766188800 + i * 3600,
        period: 3600,
        open: open,
        high: high,
        low: low,
        close: close,
        volume: volume);

void main() {
  final golden = jsonDecode(File('test/golden/ta_golden.json').readAsStringSync())
      as Map<String, dynamic>;
  final fixtures = (golden['fixtures'] as List).cast<Map<String, dynamic>>();

  for (final fixture in fixtures) {
    final name = fixture['name'] as String;
    final candles = candlesOf(fixture);
    final overlays = (fixture['overlays'] as List).cast<Map<String, dynamic>>();

    group('golden $name', () {
      test('covers every OverlayKind with its default params', () {
        final withDefaults = <OverlayKind>{};
        for (final o in overlays) {
          final kind = OverlayKind.values.byName(o['kind'] as String);
          final defaults = [
            for (final p in overlayDefByKind[kind]!.params) p.value
          ];
          if (paramsOf(o).toString() == defaults.toString()) {
            withDefaults.add(kind);
          }
        }
        expect(withDefaults, OverlayKind.values.toSet());
      });

      for (final o in overlays) {
        final kind = OverlayKind.values.byName(o['kind'] as String);
        final params = paramsOf(o);
        final weekly = o['weeklyPivots'] as bool;
        final label = '${kind.name} $params${weekly ? ' weekly' : ''}';

        test(label, () {
          final expected = (o['lines'] as List).cast<List>();
          final shifts = (o['shifts'] as List).cast<int>();
          final actual =
              computeOverlay(kind, candles, params, weeklyPivots: weekly);

          expect(actual.length, overlayDefByKind[kind]!.lines.length,
              reason: 'one line per OverlayDef.lines entry');
          expect(actual.length, expected.length);

          final mismatches = <String>[];
          var compared = 0;
          for (var l = 0; l < expected.length; l++) {
            expect(actual[l].shift, shifts[l], reason: 'shift of line $l');
            expect(actual[l].values.length, candles.length);
            for (var i = 0; i < candles.length; i++) {
              final want = (expected[l][i] as num?)?.toDouble();
              final got = actual[l].values[i];
              if (want == null || got == null) {
                if (want != got) mismatches.add('line $l [$i]: $got != $want');
                continue;
              }
              compared++;
              if (!close(got, want)) {
                mismatches.add('line $l [$i]: $got != $want '
                    '(rel ${((got - want) / want).abs()})');
              }
            }
          }
          expect(mismatches, isEmpty,
              reason: '${mismatches.length} mismatches, first: '
                  '${mismatches.take(5).join('; ')}');
          // Guard against a fixture that is all nulls passing vacuously.
          final allNullExpected = kind == OverlayKind.keltnerChannel;
          if (!allNullExpected) expect(compared, greaterThan(0));
        });
      }

      test('backtests', () {
        final expected =
            (fixture['backtests'] as List).cast<Map<String, dynamic>>();
        final actual = runAllBacktests(candles);
        expect([for (final r in actual) r.presetName],
            [for (final e in expected) e['presetName']]);
        for (var i = 0; i < expected.length; i++) {
          final e = expected[i];
          final r = actual[i];
          void check(String field, double got) {
            final want = (e[field] as num).toDouble();
            expect(close(got, want), isTrue,
                reason: '${r.presetName} $field: $got != $want');
          }

          check('profitPercent', r.profitPercent);
          check('buyHoldPercent', r.buyHoldPercent);
          check('maxDrawdownPercent', r.maxDrawdownPercent);
          check('winRatePercent', r.winRatePercent);
          expect(r.tradeCount, e['tradeCount'], reason: r.presetName);
          expect(r.beatBuyHold, e['beatBuyHold'], reason: r.presetName);
          expect([
            for (final t in r.trades) [t.$1, t.$2]
          ], e['trades'], reason: r.presetName);
          expect(r.description, isNotEmpty);
        }
      });
    });
  }

  test('golden fixtures exercise the interesting paths', () {
    // Keltner's 5% filter must both pass and reject somewhere, pivots must
    // have values, and at least one backtest must trade.
    var keltnerDrawn = 0, keltnerHidden = 0, trades = 0;
    for (final fixture in fixtures) {
      for (final o in (fixture['overlays'] as List)) {
        if (o['kind'] != 'keltnerChannel') continue;
        for (final v in (o['lines'] as List).first as List) {
          v == null ? keltnerHidden++ : keltnerDrawn++;
        }
      }
      for (final b in fixture['backtests'] as List) {
        trades += b['tradeCount'] as int;
      }
    }
    expect(keltnerDrawn, greaterThan(0));
    expect(keltnerHidden, greaterThan(0));
    expect(trades, greaterThan(0));
  });

  group('edge cases never throw', () {
    final rising = [
      for (var i = 0; i < 10; i++)
        candle(i, open: 100.0 + i, high: 102.0 + i, low: 99.0 + i, close: 101.0 + i)
    ];
    final cases = <String, List<Candle>>{
      'empty': const [],
      'one candle': [candle(0)],
      'ten candles': rising,
      'all-equal prices': [
        for (var i = 0; i < 120; i++)
          candle(i, open: 50, high: 50, low: 50, close: 50)
      ],
      'zero volume': [
        for (var i = 0; i < 120; i++)
          candle(i,
              open: 100.0 + i % 7,
              high: 103.0 + i % 7,
              low: 98.0 + i % 5,
              close: 100.0 + i % 3,
              volume: 0)
      ],
      'zero prices': [
        for (var i = 0; i < 60; i++)
          candle(i, open: 0, high: 0, low: 0, close: 0, volume: 0)
      ],
    };

    cases.forEach((name, candles) {
      test(name, () {
        for (final kind in OverlayKind.values) {
          final def = overlayDefByKind[kind]!;
          final paramSets = <List<double>>[
            [for (final p in def.params) p.value],
            [for (final p in def.params) p.min],
            [for (final p in def.params) p.max],
            const [], // missing params fall back to defaults
            [for (final _ in def.params) 0],
            [for (final _ in def.params) -3],
            [for (final _ in def.params) double.nan],
          ];
          for (final params in paramSets) {
            for (final weekly in [false, true]) {
              final lines = computeOverlay(kind, candles, params,
                  weeklyPivots: weekly);
              expect(lines.length, def.lines.length, reason: '$kind $params');
              for (final line in lines) {
                expect(line.values.length, candles.length,
                    reason: '$kind $params');
                for (final v in line.values) {
                  expect(v == null || v.isFinite, isTrue,
                      reason: '$kind $params');
                }
              }
            }
          }
        }
        expect(() => runAllBacktests(candles), returnsNormally);
      });
    });

    test('short input gives no backtests', () {
      expect(runAllBacktests(const []), isEmpty);
      expect(runAllBacktests(rising), isEmpty);
      expect(
          runAllBacktests([for (var i = 0; i < 29; i++) candle(i)]), isEmpty);
      expect(runAllBacktests([for (var i = 0; i < 30; i++) candle(i)]).length,
          6);
    });

    test('ichimoku draws nothing below 52 candles', () {
      final lines = computeOverlay(
          OverlayKind.ichimokuCloud,
          [for (var i = 0; i < 51; i++) candle(i)],
          const [9, 26, 52, 26],
          weeklyPivots: false);
      expect(lines.length, 5);
      for (final line in lines) {
        expect(line.values.every((v) => v == null), isTrue);
      }
    });

    test('volume bars echo the candle volumes', () {
      final lines = computeOverlay(OverlayKind.volumeBars, rising, const [],
          weeklyPivots: false);
      expect(lines.single.values, [for (final c in rising) c.volume]);
    });
  });
}
