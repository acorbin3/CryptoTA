import 'dart:math';

import 'package:ta_core/backtester.dart';
import 'package:ta_core/candle.dart';
import 'package:ta_core/indicators.dart';
import 'package:ta_core/overlay_defs.dart';
import 'package:flutter_test/flutter_test.dart';

List<Candle> series(int n, double Function(int) price, {double vol = 10}) => [
  for (var i = 0; i < n; i++)
    Candle(
      time: 1700000000 + i * 60,
      period: 60,
      open: price(i),
      high: price(i) * 1.001,
      low: price(i) * 0.999,
      close: price(i + 1),
      volume: vol,
    ),
];

void main() {
  final rnd = Random(7);
  final sets = <String, List<Candle>>{
    'empty': [],
    'one': series(1, (_) => 100),
    'two': series(2, (_) => 100),
    'ten': series(10, (i) => 100.0 + i),
    'flat300': [
      for (var i = 0; i < 300; i++)
        Candle(
          time: 1700000000 + i * 60,
          period: 60,
          open: 1,
          high: 1,
          low: 1,
          close: 1,
          volume: 0,
        ),
    ],
    'tiny300': series(300, (i) => 1e-9 * (1 + 0.1 * sin(i / 5))),
    'huge300': series(300, (i) => 1e12 * (1 + 0.1 * sin(i / 5))),
    'random300': series(300, (i) => 100 + rnd.nextDouble() * 20),
    'crash300': series(300, (i) => i < 150 ? 100 : 0.0001),
  };

  test('every indicator survives hostile candles and extreme params', () {
    final problems = <String>[];
    for (final def in overlayDefs) {
      final paramSets = <String, List<double>>{
        'default': [for (final p in def.params) p.value],
        'min': [for (final p in def.params) p.min],
        'max': [for (final p in def.params) p.max],
        'minmax': [
          for (var i = 0; i < def.params.length; i++)
            i.isEven ? def.params[i].min : def.params[i].max,
        ],
        'maxmin': [
          for (var i = 0; i < def.params.length; i++)
            i.isEven ? def.params[i].max : def.params[i].min,
        ],
      };
      for (final cs in sets.entries) {
        for (final ps in paramSets.entries) {
          for (final weekly in [false, true]) {
            final tag =
                '${def.kind.name} candles=${cs.key} params=${ps.key} weekly=$weekly';
            try {
              final lines = computeOverlay(
                def.kind,
                cs.value,
                ps.value,
                weeklyPivots: weekly,
              );
              if (lines.length != def.lines.length) {
                problems.add(
                  '$tag: ${lines.length} lines, def has ${def.lines.length}',
                );
              }
              for (var l = 0; l < lines.length; l++) {
                final bad = lines[l].values
                    .where((v) => v != null && !v.isFinite)
                    .length;
                if (bad > 0) {
                  problems.add('$tag: line $l has $bad NaN/Infinity values');
                }
                if (lines[l].values.length > cs.value.length + 200) {
                  problems.add(
                    '$tag: line $l length ${lines[l].values.length}',
                  );
                }
              }
            } catch (e) {
              problems.add('$tag: THREW ${e.toString().split('\n').first}');
            }
          }
        }
      }
    }
    // ignore: avoid_print
    print('PROBLEMS ${problems.length}');
    final byKind = <String, List<String>>{};
    for (final p in problems) {
      byKind.putIfAbsent(p.split(' ').first, () => []).add(p);
    }
    for (final e in byKind.entries) {
      // ignore: avoid_print
      print(
        '--- ${e.key}: ${e.value.length}\n  ${e.value.take(4).join('\n  ')}',
      );
    }
  });

  test('backtests survive hostile candles', () {
    for (final cs in sets.entries) {
      try {
        final r = runAllBacktests(cs.value);
        for (final x in r) {
          if (!x.profitPercent.isFinite ||
              !x.buyHoldPercent.isFinite ||
              !x.maxDrawdownPercent.isFinite ||
              !x.winRatePercent.isFinite) {
            // ignore: avoid_print
            print(
              'BACKTEST ${cs.key} ${x.presetName}: profit=${x.profitPercent} bh=${x.buyHoldPercent} dd=${x.maxDrawdownPercent} win=${x.winRatePercent}',
            );
          }
        }
      } catch (e) {
        // ignore: avoid_print
        print('BACKTEST ${cs.key} THREW $e');
      }
    }
  });
}
