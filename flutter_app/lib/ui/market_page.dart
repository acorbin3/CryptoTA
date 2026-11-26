import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'dialogs.dart';

import '../chart/painters.dart';
import '../data/alerts.dart';
import '../data/app_state.dart';
import '../data/models.dart';

/// Top coins by market cap with 24h / 7d sparklines. Tap a coin to chart
/// it, long-press to set a price alert, star to pin it to the top.
class MarketPage extends StatefulWidget {
  final VoidCallback onOpenChart;
  const MarketPage({super.key, required this.onOpenChart});

  @override
  State<MarketPage> createState() => _MarketPageState();
}

class _MarketPageState extends State<MarketPage>
    with AutomaticKeepAliveClientMixin {
  final AppState state = AppState.instance;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final list = state.sortedMarkets;
        // A row above the coins while there are alerts waiting to fire.
        final lead = state.alerts.isEmpty ? 0 : 1;
        return RefreshIndicator(
          onRefresh: () => state.loadMarkets(force: true),
          child: list.isEmpty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    SizedBox(
                      height: 400,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Semantics(
                            identifier: 'tv_market_status',
                            child: Text(
                              state.marketStatus ?? 'Loading market data…',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(top: 4, bottom: 24),
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: list.length + 1 + lead,
                  itemBuilder: (context, index) {
                    if (index < lead) {
                      return _AlertsRow(
                        count: state.alerts.length,
                        onTap: () => _showAlertsList(context),
                      );
                    }
                    final i = index - lead;
                    if (i == list.length) return const _DataCredit();
                    return _MarketCard(
                      coin: list[i],
                      favorite: state.favorites.contains(list[i].symbol),
                      onTap: () {
                        state.selectPair(list[i].symbol, 'USD');
                        widget.onOpenChart();
                      },
                      onLongPress: () => _showAlertDialog(context, list[i]),
                      onFavorite: () => state.toggleFavorite(list[i].symbol),
                    );
                  },
                ),
        );
      },
    );
  }

  Future<void> _showAlertDialog(BuildContext context, MarketCoin coin) async {
    final controller = TextEditingController(text: _plain(coin.price));
    final messenger = ScaffoldMessenger.of(context);

    Future<void> save(BuildContext dialogContext, bool above) async {
      final threshold = double.tryParse(controller.text.trim());
      if (!closeDialog(dialogContext)) return;
      if (threshold == null ||
          !threshold.isFinite ||
          threshold <= 0 ||
          threshold > maxAlertPrice) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Enter a valid price')),
        );
        return;
      }
      final allowed = await state.addAlert(
        PriceAlert(coin.symbol, coin.id, above, threshold),
      );
      final what =
          '${coin.symbol} ${above ? 'above' : 'below'} \$${_plain(threshold)}';
      if (allowed) {
        messenger.showSnackBar(SnackBar(content: Text('Alert set: $what')));
        return;
      }
      // Saved, but it cannot notify: say so instead of claiming it is set.
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 8),
          persist: false,
          content: Text('Alert saved for $what, but $notificationsOffText'),
          action: Platform.isIOS
              ? SnackBarAction(
                  label: 'Settings',
                  onPressed: openNotificationSettings,
                )
              : null,
        ),
      );
    }

    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Price alert for ${coin.symbol}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Notify me when ${coin.symbol} '
              '(now \$${formatPrice(coin.price)}) goes above or below:',
            ),
            Semantics(
              identifier: 'et_alert_price',
              child: TextField(
                controller: controller,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(prefixText: '\$ '),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => closeDialog(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => save(context, false),
            child: const Text('Below'),
          ),
          TextButton(
            onPressed: () => save(context, true),
            child: const Text('Above'),
          ),
        ],
      ),
    );
  }
}

/// The saved alerts, each with a button to take it off the list.
Future<void> _showAlertsList(BuildContext context) async {
  final state = AppState.instance;
  await state.refreshAlerts();
  if (!context.mounted) return;
  final allowed = notificationsAllowed();
  await showDialog<void>(
    context: context,
    builder: (context) => ListenableBuilder(
      listenable: state,
      builder: (context, _) => AlertDialog(
        title: const Text('Price alerts'),
        contentPadding: const EdgeInsets.only(top: 8),
        content: SizedBox(
          width: 360,
          child: ListView(
            shrinkWrap: true,
            children: [
              FutureBuilder<bool>(
                future: allowed,
                builder: (context, snapshot) => snapshot.data == false
                    ? const _NotificationsOffNote()
                    : const SizedBox.shrink(),
              ),
              if (state.alerts.isEmpty)
                const Padding(
                  padding: EdgeInsets.fromLTRB(24, 8, 24, 8),
                  child: Text('No price alerts. Long-press a coin to set one.'),
                ),
              for (final alert in state.alerts)
                ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.only(left: 24, right: 8),
                  title: Text(
                    '${alert.symbol} ${alert.above ? 'above' : 'below'} '
                    '\$${_plain(alert.threshold)}',
                    style: const TextStyle(fontSize: 15),
                  ),
                  trailing: IconButton(
                    tooltip: 'Delete alert',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => state.removeAlert(alert),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => closeDialog(context),
            child: const Text('Close'),
          ),
        ],
      ),
    ),
  );
}

const notificationsOffText =
    'notifications are turned off for Crypto-TA. '
    'Turn them on in Settings to be notified.';

/// Opens this app's page in the Settings app (iOS).
Future<void> openNotificationSettings() async {
  try {
    await launchUrl(Uri.parse('app-settings:'));
  } catch (e) {
    debugPrint('Could not open Settings: $e');
  }
}

class _NotificationsOffNote extends StatelessWidget {
  const _NotificationsOffNote();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 12, 4),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'These alerts cannot notify you: $notificationsOffText',
              style: TextStyle(color: Colors.amber, fontSize: 13),
            ),
          ),
          if (Platform.isIOS)
            const TextButton(
              onPressed: openNotificationSettings,
              child: Text('Settings'),
            ),
        ],
      ),
    );
  }
}

/// Shown above the coins while alerts are waiting: how many, and a way in
/// to the list where they can be deleted.
class _AlertsRow extends StatelessWidget {
  final int count;
  final VoidCallback onTap;
  const _AlertsRow({required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      color: const Color(0xFF212121),
      child: Material(
        color: Colors.transparent,
        child: Semantics(
          identifier: 'b_price_alerts',
          button: true,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              child: Row(
                children: [
                  const Icon(
                    Icons.notifications_active_outlined,
                    color: Colors.white70,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      count == 1 ? '1 price alert' : '$count price alerts',
                      style: const TextStyle(color: Colors.white, fontSize: 15),
                    ),
                  ),
                  const Text(
                    'Manage',
                    style: TextStyle(color: Color(0xFFFF4081), fontSize: 15),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Alert prices above this are typing mistakes, not targets.
const maxAlertPrice = 1e12;

/// A price as editable text: no thousands separators, no padding zeros,
/// and enough decimals that a tiny price does not become "0".
String _plain(double v) {
  var s = formatPrice(v).replaceAll(',', '');
  if (s.contains('.') && !s.contains('e')) {
    s = s.replaceFirst(RegExp(r'\.?0+$'), '');
  }
  return s;
}

String _supply(double v) {
  final s = formatFull(v, 3);
  return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
}

/// Credit for the market list's data, shown under the last coin.
class _DataCredit extends StatelessWidget {
  const _DataCredit();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 0),
      child: Semantics(
        identifier: 'tv_market_credit',
        child: const Text(
          'Market data provided by CoinGecko',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white54, fontSize: 12.5),
        ),
      ),
    );
  }
}

class _MarketCard extends StatelessWidget {
  final MarketCoin coin;
  final bool favorite;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onFavorite;
  const _MarketCard({
    required this.coin,
    required this.favorite,
    required this.onTap,
    required this.onLongPress,
    required this.onFavorite,
  });

  @override
  Widget build(BuildContext context) {
    const text = TextStyle(color: Colors.white, fontSize: 15, height: 1.3);
    final nameMaxWidth = MediaQuery.sizeOf(context).width * 0.4;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      color: const Color(0xFF212121),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(4),
                    child: coin.image == null
                        ? const SizedBox(width: 40, height: 40)
                        : Image.network(
                            coin.image!,
                            width: 40,
                            height: 40,
                            errorBuilder: (_, _, _) => const Icon(
                              Icons.monetization_on,
                              size: 40,
                              color: Colors.white38,
                            ),
                          ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // a long name wraps and is cut; it must not
                              // push the figures off the card
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: nameMaxWidth,
                                ),
                                child: Semantics(
                                  identifier: 'tv_coin_name',
                                  child: Text(
                                    coin.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: text,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '\$${formatFull(coin.marketCap, 0)} '
                                  '${_supply(coin.supply)} ${coin.symbol}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: text,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            '\$${formatPrice(coin.price)} '
                            '\$${formatFull(coin.volume24h, 0)}(24hV)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text,
                          ),
                        ],
                      ),
                    ),
                  ),
                  Semantics(
                    identifier: 'iv_favorite',
                    label: favorite ? 'Remove favorite' : 'Add favorite',
                    child: IconButton(
                      icon: Icon(
                        favorite ? Icons.star : Icons.star_border,
                        color: favorite ? Colors.amber : Colors.white54,
                        size: 28,
                      ),
                      onPressed: onFavorite,
                    ),
                  ),
                ],
              ),
              _change(coin.change24h, '24h', coin.sparkline24h),
              _change(coin.change7d, '7d', coin.sparkline7d),
            ],
          ),
        ),
      ),
    );
  }

  Widget _change(double percent, String label, List<double> values) {
    final color = percent < 0 ? downColor : upColor;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2),
          child: Text(
            '${percent.toStringAsFixed(2)}%($label)',
            style: TextStyle(color: color, fontSize: 15),
          ),
        ),
        SizedBox(
          height: 46,
          width: double.infinity,
          child: CustomPaint(painter: SparklinePainter(values)),
        ),
      ],
    );
  }
}
