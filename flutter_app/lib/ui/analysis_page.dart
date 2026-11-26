import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../chart/chart_views.dart';
import '../chart/painters.dart';
import '../data/analytics.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import 'alerts_ui.dart';
import 'backtest.dart';
import 'coin_picker.dart';
import 'overlay_drawer.dart';
import 'theme.dart';

const _panelHeight = 132.0;
const _privacyUrl = 'https://backflippedstudios.com/crypto-ta/privacy.html';
const _termsUrl = 'https://backflippedstudios.com/crypto-ta/terms.html';

class AnalysisPage extends StatefulWidget {
  const AnalysisPage({super.key});

  @override
  State<AnalysisPage> createState() => _AnalysisPageState();
}

class _AnalysisPageState extends State<AnalysisPage>
    with AutomaticKeepAliveClientMixin {
  final AppState state = AppState.instance;
  final GlobalKey _chartsKey = GlobalKey();
  bool _drawerOpen = false;

  @override
  bool get wantKeepAlive => true;

  Future<void> _share() async {
    try {
      final boundary =
          _chartsKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      final box = context.findRenderObject() as RenderBox?;
      if (boundary == null) return;
      Analytics.log('share_chart', {
        'pair': state.pairLabel,
        'interval': state.interval.label,
      });
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/cryptota_chart.png');
      await file.writeAsBytes(bytes.buffer.asUint8List());
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          text:
              '${state.pairLabel} ${state.interval.label} chart from Crypto-TA',
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (e, st) {
      debugPrint('Share failed: $e');
      Analytics.error(e, st, reason: 'share chart');
    }
  }

  Future<void> _feedback() async {
    Analytics.log('send_feedback');
    final uri = Uri(
      scheme: 'mailto',
      path: 'hello@backflippedstudios.com',
      query: 'subject=${Uri.encodeComponent('Crypto-TA feedback')}',
    );
    if (!await launchUrl(uri) && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No email app is set up')));
    }
  }

  /// Usage statistics and crash reports, on by default. See [Analytics].
  Future<void> _toggleUsageStatistics() async {
    final on = !Analytics.userEnabled;
    await Analytics.setUserEnabled(on);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          on
              ? 'Usage statistics and crash reports are on'
              : 'Usage statistics and crash reports are off',
        ),
      ),
    );
  }

  Future<void> _openPage(String url) async {
    Analytics.log('open_legal_page', {'page': url.split('/').last});
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } catch (e) {
      debugPrint('Could not open $url: $e');
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not open $url')));
    }
  }

  void _alerts() {
    final coin = state.coin;
    if (coin == null) return;
    final target = (
      symbol: coin.symbol.toUpperCase(),
      geckoId: coin.id,
      usdPrice: state.currency == 'USD' ? state.livePrice : state.usdPrice,
    );
    if (state.alerts.isEmpty) {
      showAlertDialog(
        context,
        symbol: target.symbol,
        geckoId: target.geckoId,
        usdPrice: target.usdPrice,
      );
    } else {
      showAlertsList(context, newFor: target);
    }
  }

  void _toggleDrawer() {
    if (!_drawerOpen) Analytics.log('open_overlay_drawer');
    setState(() => _drawerOpen = !_drawerOpen);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        // Back closes the indicator tray before it leaves the app.
        return PopScope(
          canPop: !_drawerOpen,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && _drawerOpen) setState(() => _drawerOpen = false);
          },
          child: LayoutBuilder(
            builder: (context, constraints) => _layout(context, constraints),
          ),
        );
      },
    );
  }

  /// Portrait: charts above the indicator tray. The tray takes at most 40%
  /// of the space left over (less when the keyboard is up), so the chart
  /// never collapses and nothing overflows. Landscape: tray beside the
  /// charts, because there is no height to spare.
  Widget _layout(BuildContext context, BoxConstraints constraints) {
    final size = constraints.biggest;
    final landscape = size.width > size.height;
    // A phone on its side: the two buttons move up beside the time periods.
    final compact = size.height < compactMaxHeight;
    final charts = RepaintBoundary(key: _chartsKey, child: _charts());
    final drawer = OverlayDrawer(
      state: state,
      onClose: () => setState(() => _drawerOpen = false),
    );
    return Column(
      children: [
        _Header(
          state: state,
          oneRow: size.width >= 600,
          onAlerts: _alerts,
          onShare: _share,
          menu: _moreMenu(),
        ),
        BarTextScale(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
            child: Row(
              children: [
                Expanded(child: _PeriodBar(state: state)),
                if (compact) ...[
                  const SizedBox(width: 8),
                  _indicatorsButton(dense: true),
                  const SizedBox(width: 6),
                  _backtestButton(dense: true),
                ],
              ],
            ),
          ),
        ),
        if (!_drawerOpen)
          Expanded(child: charts)
        else if (landscape)
          Expanded(
            child: Row(
              children: [
                Expanded(child: charts),
                SizedBox(
                  width: (size.width * 0.42).clamp(280.0, 400.0),
                  child: drawer,
                ),
              ],
            ),
          )
        else ...[
          Expanded(flex: 3, child: charts),
          Flexible(
            flex: 3,
            child: SizedBox(height: size.height * 0.42, child: drawer),
          ),
        ],
        if (!compact)
          BarTextScale(
            child: Container(
              decoration: const BoxDecoration(
                color: appBackground,
                border: Border(top: BorderSide(color: appBorder, width: 0.5)),
              ),
              padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
              child: Row(
                children: [
                  Expanded(child: _indicatorsButton()),
                  const SizedBox(width: 10),
                  Expanded(child: _backtestButton()),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _indicatorsButton({bool dense = false}) {
    final count = state.overlays.values.where((o) => o.selected).length;
    final label = count == 0 ? 'Indicators' : 'Indicators · $count';
    final style = ButtonStyle(
      visualDensity: dense ? VisualDensity.compact : null,
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 12),
      ),
      backgroundColor: WidgetStatePropertyAll(
        _drawerOpen ? appAccent.withValues(alpha: 0.2) : appSurfaceHigh,
      ),
      foregroundColor: WidgetStatePropertyAll(
        _drawerOpen ? appAccent : appText,
      ),
    );
    return Semantics(
      identifier: 'b_drawer',
      child: FilledButton.icon(
        style: style,
        icon: const Icon(Icons.stacked_line_chart, size: 19),
        label: Text(label, maxLines: 1, softWrap: false),
        onPressed: _toggleDrawer,
      ),
    );
  }

  Widget _backtestButton({bool dense = false}) {
    return Semantics(
      identifier: 'iv_backtest',
      child: FilledButton.icon(
        style: ButtonStyle(
          visualDensity: dense ? VisualDensity.compact : null,
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 12),
          ),
          backgroundColor: const WidgetStatePropertyAll(appSurfaceHigh),
          foregroundColor: const WidgetStatePropertyAll(appText),
        ),
        icon: const Icon(Icons.science_outlined, size: 19),
        label: const Text('Backtest', maxLines: 1, softWrap: false),
        onPressed: () => showBacktestDialog(context, state),
      ),
    );
  }

  Widget _moreMenu() {
    return Semantics(
      identifier: 'b_more',
      child: PopupMenuButton<VoidCallback>(
        tooltip: 'More',
        constraints: const BoxConstraints(minWidth: 220),
        padding: EdgeInsets.zero,
        onSelected: (action) => action(),
        itemBuilder: (context) => [
          PopupMenuItem(value: _feedback, child: const Text('Send feedback')),
          PopupMenuItem(
            value: _toggleUsageStatistics,
            child: Row(
              children: [
                const Expanded(child: Text('Share usage statistics')),
                const SizedBox(width: 12),
                Icon(
                  Analytics.userEnabled
                      ? Icons.check_box
                      : Icons.check_box_outline_blank,
                  size: 22,
                ),
              ],
            ),
          ),
          PopupMenuItem(
            value: () => _openPage(_privacyUrl),
            child: const Text('Privacy policy'),
          ),
          PopupMenuItem(
            value: () => _openPage(_termsUrl),
            child: const Text('Terms of service'),
          ),
        ],
        child: const SizedBox(
          width: 40,
          height: 44,
          child: Icon(Icons.more_horiz, color: appText),
        ),
      ),
    );
  }

  Widget _charts() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final panels = state.model.panels;
        final height = constraints.maxHeight;
        final mainHeight = (height - panels.length * _panelHeight).clamp(
          height * (panels.isEmpty ? 1.0 : 0.58),
          height,
        );
        return ChartPinchArea(
          viewport: state.viewport,
          child: RefreshIndicator(
            onRefresh: () => state.loadChart(manual: true),
            child: ListView(
              padding: EdgeInsets.zero,
              physics: const AlwaysScrollableScrollPhysics(
                parent: ClampingScrollPhysics(),
              ),
              children: [
                SizedBox(height: mainHeight, child: _mainChart()),
                for (final panel in panels)
                  SizedBox(
                    height: _panelHeight,
                    child: PanelChart(state: state, panel: panel),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _mainChart() {
    if (state.candles.isEmpty) {
      final failed = state.failedText;
      return Center(
        child: failed == null
            ? const CircularProgressIndicator()
            : Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      failed,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: appTextSecondary,
                        fontSize: 16,
                      ),
                    ),
                    if (state.chartNeedsRetry)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: FilledButton(
                          onPressed: () => state.loadChart(manual: true),
                          child: const Text('Retry'),
                        ),
                      ),
                  ],
                ),
              ),
      );
    }
    return Semantics(
      identifier: 'combined_chart',
      label: '${state.pairLabel} ${state.interval.label} chart',
      child: Stack(
        children: [
          PriceChart(state: state),
          if (state.loadingOlder)
            const Positioned(
              left: 0,
              top: 0,
              right: 0,
              child: LinearProgressIndicator(minHeight: 2),
            ),
        ],
      ),
    );
  }
}

/// Text in the fixed-height bars (tabs, bottom bar, chart legends) follows
/// the system text size only up to this factor; beyond it the bars would
/// clip or push their buttons off screen.
const maxBarTextScale = 1.3;

/// Applies [maxBarTextScale] to everything below it.
class BarTextScale extends StatelessWidget {
  final Widget child;
  const BarTextScale({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        textScaler: media.textScaler.clamp(maxScaleFactor: maxBarTextScale),
      ),
      child: child,
    );
  }
}

/// The coin, its price and how it has moved over the current time period,
/// with the page's actions. One row when there is width for it, else two.
class _Header extends StatelessWidget {
  final AppState state;
  final bool oneRow;
  final VoidCallback onAlerts;
  final VoidCallback onShare;
  final Widget menu;
  const _Header({
    required this.state,
    required this.oneRow,
    required this.onAlerts,
    required this.onShare,
    required this.menu,
  });

  @override
  Widget build(BuildContext context) {
    final price = state.livePrice;
    final hasPrice = price != null && price > 0;
    final change = state.periodChangePercent;
    final usd = state.usdPrice;

    final pair = Semantics(
      identifier: 'spinner_coin_type',
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => showCoinPicker(context, state),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CoinAvatar(
                symbol: state.coinSymbol,
                image: state.marketFor(state.coinSymbol)?.image,
                size: 26,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  state.pairLabel,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Icon(Icons.expand_more, color: appTextSecondary, size: 22),
            ],
          ),
        ),
      ),
    );

    final priceText = Semantics(
      identifier: 'tv_live_price',
      label: '${state.pairLabel} ${hasPrice ? formatPrice(price) : '—'}',
      excludeSemantics: true,
      child: Text(
        hasPrice ? formatPrice(price) : '—',
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          fontSize: oneRow ? 20 : 26,
          fontWeight: FontWeight.w700,
          fontFeatures: tabularFigures,
        ),
      ),
    );

    final details = <Widget>[
      if (hasPrice && change != null)
        ChangeChip(percent: change, suffix: state.interval.label),
      if (usd != null && usd > 0)
        Text(
          '≈ \$${formatPrice(usd)}',
          maxLines: 1,
          softWrap: false,
          style: const TextStyle(
            color: appTextSecondary,
            fontSize: 13,
            fontFeatures: tabularFigures,
          ),
        ),
    ];

    final source = state.source.isEmpty
        ? const SizedBox.shrink()
        : Semantics(
            identifier: 'tv_data_source',
            child: Text(
              state.source,
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(color: appTextSecondary, fontSize: 12.5),
            ),
          );

    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          identifier: 'b_alerts',
          child: IconButton(
            tooltip: 'Price alerts',
            constraints: const BoxConstraints(minWidth: 40, minHeight: 44),
            padding: EdgeInsets.zero,
            icon: Icon(
              state.alerts.isEmpty
                  ? Icons.notifications_none
                  : Icons.notifications_active,
              color: state.alerts.isEmpty ? appText : appAccent,
            ),
            onPressed: onAlerts,
          ),
        ),
        IconButton(
          tooltip: 'Share chart',
          constraints: const BoxConstraints(minWidth: 40, minHeight: 44),
          padding: EdgeInsets.zero,
          icon: const Icon(Icons.ios_share, color: appText, size: 22),
          onPressed: onShare,
        ),
        menu,
      ],
    );

    Widget spaced(List<Widget> items) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final w in items) ...[const SizedBox(width: 8), w],
      ],
    );

    return BarTextScale(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 2, 4, 4),
        child: oneRow
            ? Row(
                children: [
                  // not flexible: it would be squeezed by the spacer
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 240),
                    child: pair,
                  ),
                  const SizedBox(width: 6),
                  priceText,
                  spaced(details),
                  const Spacer(),
                  source,
                  const SizedBox(width: 6),
                  actions,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: pair,
                        ),
                      ),
                      actions,
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 0, 8, 2),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // shrinks only if price and details outgrow the row
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Row(
                                children: [priceText, spaced(details)],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        source,
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// The time periods people use most as one-tap buttons, and the full list
/// behind the last one. A period that has no button of its own shows on
/// that last button while it is selected.
class _PeriodBar extends StatelessWidget {
  final AppState state;
  const _PeriodBar({required this.state});

  static const _quick = [
    ChartInterval.m15,
    ChartInterval.h1,
    ChartInterval.h4,
    ChartInterval.d1,
    ChartInterval.w1,
  ];

  @override
  Widget build(BuildContext context) {
    final current = state.interval;
    final other = !_quick.contains(current);
    Widget cell({
      required String label,
      required bool selected,
      VoidCallback? onTap,
      bool arrow = false,
    }) {
      final box = Container(
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? appAccent.withValues(alpha: 0.2) : null,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                color: selected ? appAccent : appTextSecondary,
                fontSize: 14,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            if (arrow)
              Icon(
                Icons.arrow_drop_down,
                size: 18,
                color: selected ? appAccent : appTextSecondary,
              ),
          ],
        ),
      );
      return onTap == null
          ? box
          : InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onTap,
              child: box,
            );
    }

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: appSurface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          for (final i in _quick)
            Expanded(
              child: Semantics(
                identifier: 'period_${i.label}',
                button: true,
                selected: i == current,
                child: cell(
                  label: i.label,
                  selected: i == current,
                  onTap: () => state.selectInterval(i),
                ),
              ),
            ),
          Expanded(
            child: Semantics(
              identifier: 'spinner_time_period',
              child: PopupMenuButton<ChartInterval>(
                tooltip: 'All time periods',
                initialValue: current,
                padding: EdgeInsets.zero,
                onSelected: state.selectInterval,
                itemBuilder: (context) => [
                  for (final i in ChartInterval.values)
                    PopupMenuItem(value: i, child: Text(i.label)),
                ],
                child: cell(
                  label: other ? current.label : 'More',
                  selected: other,
                  arrow: true,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
