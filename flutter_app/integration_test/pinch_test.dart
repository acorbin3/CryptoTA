// Pinch zoom on the real app with live data, on a device or simulator:
//   flutter test integration_test/pinch_test.dart -d <device>
import 'package:cryptota/chart/chart_views.dart';
import 'package:cryptota/chart/painters.dart';
import 'package:cryptota/data/app_state.dart';
import 'package:cryptota/main.dart' as app;
import 'package:cryptota/ta/overlay_defs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

Future<void> _pinch(
  WidgetTester tester,
  Offset a0,
  Offset b0,
  Offset a1,
  Offset b1, {
  Duration hold = Duration.zero,
}) async {
  final a = await tester.createGesture(pointer: 21);
  final b = await tester.createGesture(pointer: 22);
  await a.down(a0);
  await tester.pump(const Duration(milliseconds: 20));
  await b.down(b0);
  await tester.pump(const Duration(milliseconds: 16));
  if (hold > Duration.zero) await tester.pump(hold);
  for (var i = 1; i <= 15; i++) {
    await a.moveTo(Offset.lerp(a0, a1, i / 15)!);
    await b.moveTo(Offset.lerp(b0, b1, i / 15)!);
    await tester.pump(const Duration(milliseconds: 16));
  }
  await a.up();
  await b.up();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('pinch zoom on the live chart', (tester) async {
    await app.main();
    final state = AppState.instance;
    final vp = state.viewport;

    // wait for candles from the network
    for (var i = 0; i < 300 && state.candles.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(state.candles, isNotEmpty, reason: 'chart data never loaded');
    await tester.pump(const Duration(milliseconds: 500));

    // start from a known state: RSI panel on, default zoom
    for (final kind in OverlayKind.values) {
      if (state.overlays[kind]!.selected) state.toggleOverlay(kind, false);
    }
    state.toggleOverlay(OverlayKind.rsi, true);
    await tester.pump(const Duration(milliseconds: 500));
    vp.reset(vp.total);
    await tester.pump();

    final price = tester.getRect(find.byType(PriceChart));
    final panel = tester.getRect(find.byType(PanelChart).first);
    final plot = price.width - axisWidth;
    final cx = price.left + plot / 2;
    final y = price.center.dy;
    final report = <String>[
      'screen ${tester.view.physicalSize / tester.view.devicePixelRatio}',
      'price chart $price, panel $panel, ${vp.total} slots',
    ];
    final base = vp.visible;
    final anchor = vp.start + vp.visible / 2;

    // 1. spread on the price chart: 80 px -> 240 px apart
    await _pinch(
      tester,
      Offset(cx - 40, y),
      Offset(cx + 40, y),
      Offset(cx - 120, y),
      Offset(cx + 120, y),
    );
    report.add('spread on price chart: $base -> ${vp.visible}');
    expect(vp.visible, closeTo(base / 3, 1));

    // 2. the candle between the fingers stayed where it was
    expect(vp.start + vp.visible / 2, closeTo(anchor, 0.05));

    // 3. squeeze back together
    await _pinch(
      tester,
      Offset(cx - 120, y),
      Offset(cx + 120, y),
      Offset(cx - 40, y),
      Offset(cx + 40, y),
    );
    report.add('squeeze on price chart: -> ${vp.visible}');
    expect(vp.visible, closeTo(base, 2));

    // 4. on the RSI panel
    vp.reset(vp.total);
    await tester.pump();
    final py = panel.center.dy;
    await _pinch(
      tester,
      Offset(cx - 40, py),
      Offset(cx + 40, py),
      Offset(cx - 120, py),
      Offset(cx + 120, py),
    );
    report.add('spread on RSI panel: $base -> ${vp.visible}');
    expect(vp.visible, closeTo(base / 3, 1));

    // 5. one finger on each chart
    vp.reset(vp.total);
    await tester.pump();
    final ya = panel.top - 30, yb = panel.top + 30;
    await _pinch(
      tester,
      Offset(cx - 40, ya),
      Offset(cx + 40, yb),
      Offset(cx - 120, ya),
      Offset(cx + 120, yb),
    );
    report.add('finger on each chart: $base -> ${vp.visible}');
    expect(vp.visible, closeTo(base * 100 / 247.4, 1.5));

    // 6. diagonal, held still first: no crosshair, no refresh spinner
    vp.reset(vp.total);
    await tester.pump();
    await _pinch(
      tester,
      Offset(cx - 30, y + 30),
      Offset(cx + 30, y - 30),
      Offset(cx - 110, y + 110),
      Offset(cx + 110, y - 110),
      hold: const Duration(milliseconds: 700),
    );
    report.add(
      'slow diagonal: $base -> ${vp.visible}, crosshair ${vp.crosshair}',
    );
    expect(vp.visible, lessThan(base / 3));
    expect(vp.crosshair, isNull);
    expect(find.byType(RefreshProgressIndicator), findsNothing);

    // 7. limits
    for (var i = 0; i < 4; i++) {
      await _pinch(
        tester,
        Offset(cx - 20, y),
        Offset(cx + 20, y),
        Offset(cx - 140, y),
        Offset(cx + 140, y),
      );
    }
    report.add('max zoom in: ${vp.visible}');
    expect(vp.visible, 12);
    for (var i = 0; i < 8; i++) {
      await _pinch(
        tester,
        Offset(cx - 140, y),
        Offset(cx + 140, y),
        Offset(cx - 20, y),
        Offset(cx + 20, y),
      );
    }
    report.add('max zoom out: ${vp.visible} of ${vp.total}');
    expect(vp.visible, vp.total.toDouble());

    // 8. double-tap resets
    await tester.tapAt(Offset(cx, y));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(Offset(cx, y));
    await tester.pump(const Duration(milliseconds: 600));
    report.add('double-tap: ${vp.visible}');
    expect(vp.visible, base);

    state.toggleOverlay(OverlayKind.rsi, false);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    // ignore: avoid_print
    print('PINCH REPORT\n${report.join('\n')}');
  });
}
