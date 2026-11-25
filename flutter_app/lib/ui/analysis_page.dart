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
import 'backtest.dart';
import 'coin_picker.dart';
import 'overlay_drawer.dart';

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
      query: 'subject=${Uri.encodeComponent('CryptoTA Feedback (v3.0.0)')}',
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
          child: _layout(context),
        );
      },
    );
  }

  /// Portrait: charts above the indicator tray. The tray takes at most 40%
  /// of the space left over (less when the keyboard is up), so the chart
  /// never collapses and nothing overflows. Landscape: tray beside the
  /// charts, because there is no height to spare.
  Widget _layout(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height;
    final charts = RepaintBoundary(key: _chartsKey, child: _charts());
    final drawer = OverlayDrawer(
      state: state,
      onClose: () => setState(() => _drawerOpen = false),
    );
    return Column(
      children: [
        _PriceHeader(state: state),
        if (!_drawerOpen)
          Expanded(child: charts)
        else if (landscape)
          Expanded(
            child: Row(
              children: [
                Expanded(child: charts),
                SizedBox(
                  width: (size.width * 0.42).clamp(260.0, 380.0),
                  child: drawer,
                ),
              ],
            ),
          )
        else ...[
          Expanded(flex: 3, child: charts),
          Flexible(
            flex: 2,
            child: SizedBox(height: size.height * 0.34, child: drawer),
          ),
        ],
        _bottomBar(context),
      ],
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
        child: failed != null
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  failed,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 16),
                ),
              )
            : const CircularProgressIndicator(),
      );
    }
    return Semantics(
      identifier: 'combined_chart',
      label: '${state.pairLabel} ${state.interval.label} chart',
      child: PriceChart(state: state),
    );
  }

  /// The coin button, then the data source if there is room for it. A long
  /// symbol is cut with an ellipsis; the drawer button after this is never
  /// pushed off screen.
  Widget _pairAndSource(BuildContext context) {
    const pairStyle = TextStyle(color: Colors.white, fontSize: 19);
    const sourceStyle = TextStyle(color: Colors.white54, fontSize: 12.5);
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaler = MediaQuery.textScalerOf(context);
        double width(String text, TextStyle style) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
            maxLines: 1,
          )..layout();
          final w = painter.width;
          painter.dispose();
          return w;
        }

        // label + 8 padding + 24 arrow
        final pairWidth = width(state.pairLabel, pairStyle) + 32;
        final sourceWidth = width(state.source, sourceStyle) + 6;
        final showSource =
            state.source.isNotEmpty &&
            constraints.maxWidth - pairWidth >= sourceWidth;
        return Row(
          children: [
            // With the source shown the label takes its own width (it was
            // measured to fit); otherwise it shrinks with an ellipsis.
            Flexible(
              flex: showSource ? 0 : 1,
              child: Semantics(
                identifier: 'spinner_coin_type',
                button: true,
                child: InkWell(
                  onTap: () => showCoinPicker(context, state),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 10,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            state.pairLabel,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: pairStyle,
                          ),
                        ),
                        const Icon(Icons.arrow_drop_down, color: Colors.white),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (showSource)
              Expanded(
                child: Semantics(
                  identifier: 'tv_data_source',
                  child: Text(
                    state.source,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    softWrap: false,
                    style: sourceStyle,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _bottomBar(BuildContext context) {
    const iconColor = Colors.white;
    const compact = BoxConstraints(minWidth: 42, minHeight: 48);
    return Material(
      color: Colors.black,
      child: SafeArea(
        top: false,
        child: BarTextScale(
          child: SizedBox(
            height: 52,
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Share chart',
                  constraints: compact,
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.share, color: iconColor),
                  onPressed: _share,
                ),
                Semantics(
                  identifier: 'b_more',
                  child: PopupMenuButton<VoidCallback>(
                    tooltip: 'More',
                    constraints: const BoxConstraints(minWidth: 200),
                    padding: EdgeInsets.zero,
                    color: const Color(0xFF424242),
                    onSelected: (action) => action(),
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: _feedback,
                        child: const Text('Send feedback'),
                      ),
                      PopupMenuItem(
                        value: _toggleUsageStatistics,
                        child: Row(
                          children: [
                            const Expanded(
                              child: Text('Share usage statistics'),
                            ),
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
                      width: 42,
                      height: 48,
                      child: Icon(Icons.more_vert, color: iconColor),
                    ),
                  ),
                ),
                Semantics(
                  identifier: 'iv_backtest',
                  child: IconButton(
                    tooltip: 'Backtest strategies',
                    constraints: compact,
                    padding: EdgeInsets.zero,
                    icon: const Icon(
                      Icons.play_arrow,
                      color: iconColor,
                      size: 30,
                    ),
                    onPressed: () => showBacktestDialog(context, state),
                  ),
                ),
                const SizedBox(width: 6),
                Semantics(
                  identifier: 'spinner_time_period',
                  child: PopupMenuButton<ChartInterval>(
                    tooltip: 'Time period',
                    initialValue: state.interval,
                    onSelected: state.selectInterval,
                    color: const Color(0xFF424242),
                    itemBuilder: (context) => [
                      for (final i in ChartInterval.values)
                        PopupMenuItem(value: i, child: Text(i.label)),
                    ],
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 10,
                      ),
                      child: Text(
                        state.interval.label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(child: _pairAndSource(context)),
                Semantics(
                  identifier: 'b_drawer',
                  label: 'indicator drawer button',
                  child: IconButton(
                    constraints: compact,
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      _drawerOpen ? Icons.arrow_downward : Icons.arrow_forward,
                      color: iconColor,
                    ),
                    onPressed: () {
                      if (!_drawerOpen) Analytics.log('open_overlay_drawer');
                      setState(() => _drawerOpen = !_drawerOpen);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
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

class _PriceHeader extends StatelessWidget {
  final AppState state;
  const _PriceHeader({required this.state});

  String _diff(double diff, double price) {
    final s = price.abs() >= 1
        ? diff.abs().toStringAsFixed(2)
        : formatPrice(diff.abs());
    return diff >= 0 ? '+$s' : '-$s';
  }

  @override
  Widget build(BuildContext context) {
    final price = state.livePrice;
    final color = state.priceDiff < 0 ? downColor : upColor;
    final text = price == null || price <= 0
        ? '${state.pairLabel} —'
        : '${state.pairLabel} ${formatPrice(price)}(${_diff(state.priceDiff, price)})';
    final usd = state.usdPrice;
    return Container(
      color: Colors.black,
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Semantics(
            identifier: 'tv_live_price',
            child: Text(text, style: TextStyle(color: color, fontSize: 17)),
          ),
          if (usd != null && usd > 0)
            Text(
              '≈ \$${formatPrice(usd)}',
              style: const TextStyle(color: Colors.white60, fontSize: 12),
            ),
        ],
      ),
    );
  }
}
