import 'package:cryptota/chart/chart_views.dart';
import 'package:cryptota/chart/painters.dart';
import 'package:cryptota/chart/viewport.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// The analysis page layout: a tall price chart and short indicator panels
// in a pull-to-refresh list, all sharing one viewport.
const _priceHeight = 340.0;
const _panelHeight = 132.0;
const _width = 800.0;
const _plotWidth = _width - axisWidth;

late ScrollController _scroll;
int _refreshes = 0;

Future<ChartViewport> _pump(
  WidgetTester tester, {
  int total = 400,
  int panels = 1,
}) async {
  final vp = ChartViewport()..reset(total);
  _scroll = ScrollController();
  _refreshes = 0;
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ChartPinchArea(
          viewport: vp,
          child: RefreshIndicator(
            onRefresh: () async => _refreshes++,
            child: ListView(
              controller: _scroll,
              padding: EdgeInsets.zero,
              physics: const AlwaysScrollableScrollPhysics(
                parent: ClampingScrollPhysics(),
              ),
              children: [
                SizedBox(
                  height: _priceHeight,
                  child: ChartGestures(
                    key: const ValueKey('price'),
                    viewport: vp,
                    child: const ColoredBox(color: Colors.black),
                  ),
                ),
                for (var i = 0; i < panels; i++)
                  SizedBox(
                    height: _panelHeight,
                    child: ChartGestures(
                      key: ValueKey('panel$i'),
                      viewport: vp,
                      child: const ColoredBox(color: Colors.blueGrey),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  return vp;
}

/// Two fingers go down at [a0] and [b0], move to [a1] and [b1] in [steps]
/// frames, then lift. [hold] keeps them still first.
Future<void> _pinch(
  WidgetTester tester,
  Offset a0,
  Offset b0,
  Offset a1,
  Offset b1, {
  int steps = 12,
  Duration hold = Duration.zero,
  bool lift = true,
  List<TestGesture>? out,
}) async {
  final a = await tester.createGesture(pointer: 11);
  final b = await tester.createGesture(pointer: 12);
  await a.down(a0);
  await tester.pump(const Duration(milliseconds: 20));
  await b.down(b0);
  await tester.pump(const Duration(milliseconds: 16));
  if (hold > Duration.zero) await tester.pump(hold);
  for (var i = 1; i <= steps; i++) {
    final t = i / steps;
    await a.moveTo(Offset.lerp(a0, a1, t)!);
    await b.moveTo(Offset.lerp(b0, b1, t)!);
    await tester.pump(const Duration(milliseconds: 16));
  }
  out?.addAll([a, b]);
  if (lift) {
    await a.up();
    await b.up();
    await tester.pump();
  }
}

double _slotAtX(ChartViewport vp, double x) =>
    vp.start + vp.visible * (x / _plotWidth);

void main() {
  testWidgets('spreading two fingers zooms in', (tester) async {
    final vp = await _pump(tester);
    expect(vp.visible, 120);
    await _pinch(
      tester,
      const Offset(300, 150),
      const Offset(400, 150),
      const Offset(200, 150),
      const Offset(500, 150),
    );
    // fingers went from 100 px apart to 300 px apart
    expect(vp.visible, closeTo(40, 0.5));
  });

  testWidgets('pinching two fingers together zooms out', (tester) async {
    final vp = await _pump(tester);
    await _pinch(
      tester,
      const Offset(200, 150),
      const Offset(500, 150),
      const Offset(300, 150),
      const Offset(400, 150),
    );
    expect(vp.visible, closeTo(360, 1));
  });

  testWidgets('zoom stops at 12 candles and at the whole chart', (
    tester,
  ) async {
    final vp = await _pump(tester);
    for (var i = 0; i < 4; i++) {
      await _pinch(
        tester,
        const Offset(340, 150),
        const Offset(400, 150),
        const Offset(60, 150),
        const Offset(700, 150),
      );
    }
    expect(vp.visible, ChartViewport.minVisible);
    for (var i = 0; i < 6; i++) {
      await _pinch(
        tester,
        const Offset(60, 150),
        const Offset(700, 150),
        const Offset(340, 150),
        const Offset(400, 150),
      );
    }
    expect(vp.visible, 400);
    expect(vp.start, 0);
  });

  testWidgets('the candle between the fingers stays put', (tester) async {
    final vp = await _pump(tester);
    vp.panBy(-150); // away from the right edge so nothing clamps
    const mid = 250.0;
    final before = _slotAtX(vp, mid);
    await _pinch(
      tester,
      const Offset(mid - 40, 150),
      const Offset(mid + 40, 150),
      const Offset(mid - 160, 150),
      const Offset(mid + 160, 150),
    );
    expect(vp.visible, closeTo(30, 0.5));
    expect(_slotAtX(vp, mid), closeTo(before, 0.01));
  });

  testWidgets('pinching an indicator panel zooms every chart', (tester) async {
    final vp = await _pump(tester);
    const y = _priceHeight + 60;
    await _pinch(
      tester,
      const Offset(300, y),
      const Offset(400, y),
      const Offset(200, y),
      const Offset(500, y),
    );
    expect(vp.visible, closeTo(40, 0.5));
  });

  testWidgets('one finger on the price chart and one on a panel still zooms', (
    tester,
  ) async {
    final vp = await _pump(tester);
    await _pinch(
      tester,
      const Offset(300, _priceHeight - 40),
      const Offset(400, _priceHeight + 40),
      const Offset(200, _priceHeight - 40),
      const Offset(500, _priceHeight + 40),
    );
    // 80 px apart vertically throughout: 128 px -> 310 px between fingers
    expect(vp.visible, closeTo(49.5, 0.5));
  });

  testWidgets('a diagonal pinch zooms without scrolling or refreshing', (
    tester,
  ) async {
    // five panels so the list can scroll
    final vp = await _pump(tester, panels: 5);
    _scroll.jumpTo(60);
    await tester.pump();
    await _pinch(
      tester,
      const Offset(330, 190),
      const Offset(400, 120),
      const Offset(200, 290),
      const Offset(500, 40),
    );
    await tester.pumpAndSettle();
    expect(vp.visible, lessThan(60));
    expect(_scroll.offset, 60);
    expect(_refreshes, 0);
  });

  testWidgets('fingers stacked vertically still zoom', (tester) async {
    final vp = await _pump(tester);
    await _pinch(
      tester,
      const Offset(400, 140),
      const Offset(400, 200),
      const Offset(400, 60),
      const Offset(400, 300),
    );
    await tester.pumpAndSettle();
    expect(vp.visible, closeTo(30, 0.5));
    expect(_refreshes, 0);
  });

  testWidgets('a slow pinch does not bring up the crosshair', (tester) async {
    final vp = await _pump(tester);
    await _pinch(
      tester,
      const Offset(300, 150),
      const Offset(400, 150),
      const Offset(200, 150),
      const Offset(500, 150),
      hold: const Duration(milliseconds: 700),
    );
    expect(vp.crosshair, isNull);
    expect(vp.visible, closeTo(40, 0.5));
  });

  testWidgets('letting go after a pinch does not fling the chart', (
    tester,
  ) async {
    final vp = await _pump(tester);
    vp.panBy(-150);
    await _pinch(
      tester,
      const Offset(300, 150),
      const Offset(400, 150),
      const Offset(100, 150),
      const Offset(600, 150),
      steps: 4, // fast
    );
    final start = vp.start;
    final visible = vp.visible;
    await tester.pumpAndSettle();
    expect(vp.start, start);
    expect(vp.visible, visible);
  });

  testWidgets('lifting one finger does not jump, and the other can pan', (
    tester,
  ) async {
    final vp = await _pump(tester);
    vp.panBy(-150);
    final fingers = <TestGesture>[];
    await _pinch(
      tester,
      const Offset(300, 150),
      const Offset(400, 150),
      const Offset(200, 150),
      const Offset(500, 150),
      lift: false,
      out: fingers,
    );
    final start = vp.start;
    final visible = vp.visible;
    await fingers[1].up();
    await tester.pump(const Duration(milliseconds: 16));
    expect(vp.start, start);
    expect(vp.visible, visible);
    // the remaining finger drags 100 px to the right: older candles come in
    for (var i = 1; i <= 10; i++) {
      await fingers[0].moveTo(Offset(200 + i * 10, 150));
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(vp.visible, visible);
    expect(vp.start, closeTo(start - 100 / (_plotWidth / visible), 0.6));
    await fingers[0].up();
    await tester.pumpAndSettle();
  });

  testWidgets('a second pinch picks up where the first left off', (
    tester,
  ) async {
    final vp = await _pump(tester);
    await _pinch(
      tester,
      const Offset(300, 150),
      const Offset(400, 150),
      const Offset(250, 150),
      const Offset(450, 150),
    );
    expect(vp.visible, closeTo(60, 0.5));
    await _pinch(
      tester,
      const Offset(300, 150),
      const Offset(400, 150),
      const Offset(250, 150),
      const Offset(450, 150),
    );
    expect(vp.visible, closeTo(30, 0.5));
  });

  testWidgets('pinch works while the crosshair is showing and keeps it', (
    tester,
  ) async {
    final vp = await _pump(tester);
    await tester.longPressAt(const Offset(300, 150));
    await tester.pump();
    final slot = vp.crosshair;
    expect(slot, isNotNull);
    await _pinch(
      tester,
      const Offset(300, 150),
      const Offset(400, 150),
      const Offset(200, 150),
      const Offset(500, 150),
    );
    expect(vp.visible, closeTo(40, 0.5));
    expect(vp.crosshair, slot);
  });

  testWidgets('double-tap restores the default zoom', (tester) async {
    final vp = await _pump(tester);
    await _pinch(
      tester,
      const Offset(300, 150),
      const Offset(400, 150),
      const Offset(200, 150),
      const Offset(500, 150),
    );
    expect(vp.visible, lessThan(60));
    await tester.tapAt(const Offset(300, 150));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(const Offset(300, 150));
    await tester.pumpAndSettle();
    expect(vp.visible, 120);
    expect(vp.start, 280);
  });

  testWidgets('a pinch with few candles cannot zoom past the data', (
    tester,
  ) async {
    final vp = await _pump(tester, total: 30);
    expect(vp.visible, 30);
    await _pinch(
      tester,
      const Offset(200, 150),
      const Offset(500, 150),
      const Offset(300, 150),
      const Offset(400, 150),
    );
    expect(vp.visible, 30);
    expect(vp.start, 0);
  });

  testWidgets('two fingers sliding together drag the chart, zoom unchanged', (
    tester,
  ) async {
    final vp = await _pump(tester);
    vp.panBy(-150);
    final start = vp.start;
    await _pinch(
      tester,
      const Offset(300, 150),
      const Offset(400, 150),
      const Offset(423, 150),
      const Offset(523, 150),
    );
    await tester.pumpAndSettle();
    expect(vp.visible, closeTo(120, 0.01));
    // 123 px right at 6.15 px per candle = 20 candles back
    expect(vp.start, closeTo(start - 20, 0.1));
  });

  testWidgets('a third finger landing mid-pinch does not jump the chart', (
    tester,
  ) async {
    final vp = await _pump(tester);
    final fingers = <TestGesture>[];
    await _pinch(
      tester,
      const Offset(300, 150),
      const Offset(400, 150),
      const Offset(200, 150),
      const Offset(500, 150),
      lift: false,
      out: fingers,
    );
    final visible = vp.visible;
    final start = vp.start;
    final c = await tester.createGesture(pointer: 13);
    await c.down(const Offset(650, 200));
    await tester.pump(const Duration(milliseconds: 16));
    await c.moveTo(const Offset(700, 260));
    await tester.pump(const Duration(milliseconds: 16));
    expect(vp.visible, visible);
    expect(vp.start, start);
    await c.up();
    await fingers[0].up();
    await fingers[1].up();
    await tester.pumpAndSettle();
    expect(vp.visible, visible);
  });

  testWidgets('one finger still pans, flings and shows the crosshair', (
    tester,
  ) async {
    final vp = await _pump(tester);
    vp.panBy(-150);
    final start = vp.start;
    await tester.dragFrom(const Offset(300, 150), const Offset(123, 0));
    await tester.pump();
    expect(vp.start, lessThan(start - 15));
    expect(vp.visible, 120);
    final afterDrag = vp.start;
    await tester.flingFrom(const Offset(300, 150), const Offset(150, 0), 1500);
    await tester.pumpAndSettle();
    expect(vp.start, lessThan(afterDrag - 30));
    await tester.longPressAt(const Offset(369, 150));
    await tester.pump();
    expect(vp.crosshair, (vp.start + 60).floor());
    await tester.tapAt(const Offset(300, 150));
    await tester.pump(const Duration(milliseconds: 400));
    expect(vp.crosshair, isNull);
  });

  testWidgets('one finger still scrolls the panels and pulls to refresh', (
    tester,
  ) async {
    await _pump(tester, panels: 5);
    await tester.dragFrom(const Offset(300, 400), const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(_scroll.offset, greaterThan(80));
    _scroll.jumpTo(0);
    await tester.pump();
    await tester.fling(
      find.byKey(const ValueKey('price')),
      const Offset(0, 320),
      900,
    );
    await tester.pumpAndSettle();
    expect(_refreshes, 1);
  });

  testWidgets('a chart that was never touched goes away cleanly', (
    tester,
  ) async {
    await _pump(tester, panels: 2);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  test('a data refresh keeps the zoom level', () {
    final vp = ChartViewport()..reset(400);
    vp.zoomBy(3, 0.5);
    vp.panBy(-100);
    final start = vp.start;
    vp.setTotal(401);
    expect(vp.visible, 40);
    expect(vp.start, start);
    // glued to the newest candle when already there
    vp.panBy(1000);
    vp.setTotal(402);
    expect(vp.start, 402 - 40);
  });
}
