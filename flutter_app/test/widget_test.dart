import 'package:cryptota/data/candles.dart';
import 'package:cryptota/ta/candle.dart';
import 'package:flutter_test/flutter_test.dart';

Candle _c(int time, int period, double o, double h, double l, double c,
        [double v = 1]) =>
    Candle(time: time, period: period, open: o, high: h, low: l, close: c, volume: v);

void main() {
  test('aggregates hourly candles into 4h candles aligned to the epoch', () {
    final src = [
      for (var i = 0; i < 8; i++)
        _c(i * 3600, 3600, 10.0 + i, 12.0 + i, 9.0 + i, 11.0 + i, 2)
    ];
    final out = aggregateCandles(src, 4 * 3600);
    expect(out.length, 2);
    expect(out[0].time, 0);
    expect(out[0].open, 10);
    expect(out[0].high, 15);
    expect(out[0].low, 9);
    expect(out[0].close, 14);
    expect(out[0].volume, 8);
    expect(out[1].time, 4 * 3600);
  });

  test('weekly candles start on Monday 00:00 UTC', () {
    // 2024-01-01 was a Monday
    final monday = DateTime.utc(2024, 1, 1).millisecondsSinceEpoch ~/ 1000;
    final src = [
      for (var i = 0; i < 14; i++) _c(monday + i * 86400, 86400, 1, 2, 1, 1.5)
    ];
    final out = aggregateCandles(src, 7 * 86400);
    expect(out.length, 2);
    expect(out[0].time, monday);
    expect(out[1].time, monday + 7 * 86400);
  });

  test('same-size aggregation returns the source', () {
    final src = [_c(0, 300, 1, 2, 1, 1.5), _c(300, 300, 1.5, 2, 1, 1.2)];
    expect(aggregateCandles(src, 300).length, 2);
    expect(aggregateCandles(const [], 300), isEmpty);
  });

  test('coinbase rows are sorted, de-duplicated and gap-free', () {
    final rows = [
      [120, 9.0, 12.0, 11.5, 10.0, 5.0],
      [60, 10.0, 11.0, 10.5, 10.8, 3.0],
      [60, 10.0, 11.0, 10.5, 10.8, 3.0],
      [0, 0.0, 11.0, 10.5, 0.0, 3.0],
    ];
    final out = parseCoinbaseCandles(rows, 60);
    expect(out.length, 2);
    expect(out[0].time, 60);
    expect(out[1].open, out[0].close);
    expect(out[1].high, 12);
  });

  test('series points become candles that open at the previous close', () {
    final prices = <List<num>>[
      [0, 10],
      [100000, 12],
      [200000, 11],
      [300000, 13],
      [400000, 9],
    ];
    final volumes = <List<num>>[
      [0, 100],
      [300000, 200],
      [600000, 300],
    ];
    final out = buildCandlesFromSeries(prices, volumes, 300);
    expect(out.length, 2);
    expect(out[0].open, 10);
    expect(out[0].high, 12);
    expect(out[0].close, 11);
    expect(out[0].volume, 200);
    expect(out[1].open, 11);
    expect(out[1].high, 13);
    expect(out[1].low, 9);
    expect(out[1].close, 9);
  });
}
