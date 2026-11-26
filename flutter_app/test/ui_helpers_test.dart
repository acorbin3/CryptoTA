import 'package:cryptota/ta/overlay_defs.dart';
import 'package:cryptota/ui/overlay_drawer.dart';
import 'package:cryptota/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('large amounts are shortened with three significant digits', () {
    expect(formatCompact(1222560118308), '1.22T');
    expect(formatCompact(35451647072), '35.5B');
    expect(formatCompact(208368051969), '208B');
    expect(formatCompact(20117703), '20.1M');
    expect(formatCompact(8720), '8.72K');
    expect(formatCompact(950), '950');
    expect(formatCompact(0.5), '0.50');
  });

  test('every indicator is listed under a group, and no group is empty', () {
    final used = {for (final d in overlayDefs) overlayCategory(d.kind)};
    expect(used, OverlayCategory.values.toSet());
    expect(overlayCategory(OverlayKind.rsi), OverlayCategory.momentum);
    expect(
      overlayCategory(OverlayKind.bollingerBands),
      OverlayCategory.volatility,
    );
    expect(overlayCategory(OverlayKind.volumeBars), OverlayCategory.volume);
    expect(overlayCategory(OverlayKind.pivotPoint), OverlayCategory.levels);
    expect(
      overlayCategory(OverlayKind.simpleMovingAverage),
      OverlayCategory.trend,
    );
  });
}
