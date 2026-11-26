import 'package:cryptota/data/candles.dart';
import 'package:cryptota/ta/candle.dart';
import 'package:flutter_test/flutter_test.dart';

Candle c(int time, double close, {int period = 60, double? open}) => Candle(
  time: time,
  period: period,
  open: open ?? close,
  high: close + 1,
  low: close - 1,
  close: close,
  volume: 1,
);

void main() {
  group('prependOlderCandles', () {
    test('puts older candles in front and joins at the previous close', () {
      final current = [c(300, 10), c(360, 11)];
      final older = [c(180, 7), c(240, 5)];
      final merged = prependOlderCandles(current, older, dropFirst: false);
      expect(merged.map((e) => e.time), [180, 240, 300, 360]);
      expect(merged[2].open, 5);
      expect(merged[2].low, 5);
      expect(merged[2].close, 10);
    });

    test('ignores candles that overlap what is already there', () {
      final current = [c(300, 10), c(360, 11)];
      final older = [c(240, 5), c(300, 99), c(360, 99)];
      final merged = prependOlderCandles(current, older, dropFirst: false);
      expect(merged.map((e) => e.time), [240, 300, 360]);
      expect(merged[1].close, 10);
    });

    test('replaces a partly built first candle when rolled up', () {
      final current = [c(360, 1, period: 180), c(540, 2, period: 180)];
      final older = [c(180, 8, period: 180), c(360, 9, period: 180)];
      final merged = prependOlderCandles(current, older, dropFirst: true);
      expect(merged.map((e) => e.time), [180, 360, 540]);
      expect(merged[1].close, 9);
    });

    test('nothing older leaves the list as it was', () {
      final current = [c(300, 10), c(360, 11)];
      expect(prependOlderCandles(current, [], dropFirst: false), current);
    });
  });

  group('mergeRefreshedCandles', () {
    test('keeps earlier history in front of a refresh', () {
      final existing = [c(60, 1), c(120, 2), c(180, 3), c(240, 4)];
      final fresh = [c(180, 3), c(240, 4.5), c(300, 5)];
      final merged = mergeRefreshedCandles(existing, fresh);
      expect(merged.map((e) => e.time), [60, 120, 180, 240, 300]);
      expect(merged[3].close, 4.5);
    });

    test('a refresh that reaches as far back replaces everything', () {
      final existing = [c(180, 3), c(240, 4)];
      final fresh = [c(120, 2), c(180, 3), c(240, 4)];
      expect(mergeRefreshedCandles(existing, fresh), fresh);
    });

    test('drops old history that no longer overlaps', () {
      final existing = [c(60, 1), c(120, 2)];
      final fresh = [c(600, 9), c(660, 10)];
      expect(mergeRefreshedCandles(existing, fresh), fresh);
    });
  });
}
