import 'package:flutter_test/flutter_test.dart';
import 'package:cryptota/chart/viewport.dart';

void main() {
  test(
    'padding added by an indicator does not push every candle off screen',
    () {
      // a newly listed stock: 6 monthly candles and the usual 2 slots of padding
      final v = ChartViewport()..reset(8, candles: 6);
      expect(v.start, 0);
      // Ichimoku draws 26 slots ahead: 27 slots of padding
      v.setTotal(33, candles: 6);
      expect(v.start < 6, isTrue, reason: 'a candle must stay in view');
      expect(v.start, 0, reason: 'the candles should not move at all');
    },
  );

  test('zoomed in at the newest candle, turning on a shifted indicator keeps '
      'the candles where they were', () {
    final v = ChartViewport()..reset(502, candles: 500);
    v.zoomBy(10, 1); // 12 slots, at the right edge
    final before = v.start;
    v.setTotal(527, candles: 500);
    expect(v.start, before);
    v.setTotal(502, candles: 500);
    expect(v.start, before);
  });

  test('the view cannot be panned to where no candle is visible', () {
    final v = ChartViewport()..reset(527, candles: 500);
    v.zoomBy(10, 1);
    v.panBy(1000);
    expect(v.start < 500, isTrue);
  });

  test('a refresh that adds a candle still follows the newest candle', () {
    final v = ChartViewport()..reset(502, candles: 500);
    final before = v.start;
    v.setTotal(503, candles: 501);
    expect(v.start, before + 1);
  });

  test('without a candle count the old behaviour holds', () {
    final v = ChartViewport()..reset(502);
    v.setTotal(503);
    expect(v.atRightEdge, isTrue);
  });
}
