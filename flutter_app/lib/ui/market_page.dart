import 'package:flutter/material.dart';

import '../chart/painters.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import 'alerts_ui.dart';
import 'theme.dart';

/// Top coins by market cap, one compact row each. Tap a coin to chart it,
/// the bell to set a price alert, the star to pin it to the top, and
/// long-press for its figures.
class MarketPage extends StatefulWidget {
  final VoidCallback onOpenChart;

  /// Marks the charted coin's row when the list sits beside the chart.
  final bool highlightSelected;
  const MarketPage({
    super.key,
    required this.onOpenChart,
    this.highlightSelected = false,
  });

  @override
  State<MarketPage> createState() => _MarketPageState();
}

class _MarketPageState extends State<MarketPage>
    with AutomaticKeepAliveClientMixin {
  final AppState state = AppState.instance;

  @override
  bool get wantKeepAlive => true;

  void _open(MarketCoin coin) {
    state.selectPair(coin.symbol, 'USD');
    widget.onOpenChart();
  }

  void _alert(MarketCoin coin) => showAlertDialog(
    context,
    symbol: coin.symbol,
    geckoId: coin.id,
    usdPrice: coin.price,
  );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    // rows are a fixed grid of name, sparkline and price
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: _list(),
    );
  }

  Widget _list() {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final list = state.sortedMarkets;
        if (list.isEmpty) return _status();
        // A row above the coins while there are alerts waiting to fire.
        final lead = state.alerts.isEmpty ? 1 : 2;
        return RefreshIndicator(
          onRefresh: () => state.loadMarkets(force: true),
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 24),
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: list.length + 1 + lead,
            itemBuilder: (context, index) {
              if (index == 0) return const _ColumnCaptions();
              if (index < lead) {
                return _AlertsRow(
                  count: state.alerts.length,
                  onTap: () => showAlertsList(context),
                );
              }
              final i = index - lead;
              if (i == list.length) return const _DataCredit();
              final coin = list[i];
              return _MarketRow(
                coin: coin,
                favorite: state.favorites.contains(coin.symbol),
                selected:
                    widget.highlightSelected &&
                    coin.symbol.toLowerCase() == state.coinSymbol,
                onTap: () => _open(coin),
                onLongPress: () => _showDetails(coin),
                onFavorite: () => state.toggleFavorite(coin.symbol),
                onAlert: () => _alert(coin),
              );
            },
          ),
        );
      },
    );
  }

  Widget _status() {
    return RefreshIndicator(
      onRefresh: () => state.loadMarkets(force: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: 360,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!state.marketsNeedRetry)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 16),
                        child: CircularProgressIndicator(),
                      ),
                    Semantics(
                      identifier: 'tv_market_status',
                      child: Text(
                        state.marketStatus ?? 'Loading market data…',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: appTextSecondary,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    if (state.marketsNeedRetry)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: FilledButton(
                          onPressed: () => state.loadMarkets(force: true),
                          child: const Text('Retry'),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// A coin's figures, with the two things that can be done with it.
  Future<void> _showDetails(MarketCoin coin) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CoinAvatar(symbol: coin.symbol, image: coin.image, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          coin.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${coin.symbol} · Rank #${coin.rank}',
                          style: const TextStyle(
                            color: appTextSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '\$${formatPrice(coin.price)}',
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      fontFeatures: tabularFigures,
                    ),
                  ),
                  ChangeChip(percent: coin.change24h, suffix: '24h'),
                  ChangeChip(percent: coin.change7d, suffix: '7d'),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 70,
                width: double.infinity,
                child: CustomPaint(painter: SparklinePainter(coin.sparkline7d)),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _Stat(
                      'Market cap',
                      '\$${formatCompact(coin.marketCap)}',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _Stat(
                      '24h volume',
                      '\$${formatCompact(coin.volume24h)}',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _Stat(
                      'Supply',
                      '${formatCompact(coin.supply)} ${coin.symbol}',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.notifications_none, size: 20),
                      label: const Text('Set alert'),
                      onPressed: () {
                        Navigator.of(sheet).pop();
                        _alert(coin);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.candlestick_chart, size: 20),
                      label: const Text('Open chart'),
                      onPressed: () {
                        Navigator.of(sheet).pop();
                        _open(coin);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  const _Stat(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: appSurfaceHigh,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: appTextSecondary, fontSize: 12),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                fontFeatures: tabularFigures,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Shared by the caption row and the coin rows so the columns line up.
const _starWidth = 40.0;
const _sparkWidth = 58.0;
const _priceWidth = 96.0;
const _bellWidth = 40.0;

class _ColumnCaptions extends StatelessWidget {
  const _ColumnCaptions();

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(color: appTextSecondary, fontSize: 11.5);
    return const Padding(
      padding: EdgeInsets.fromLTRB(0, 8, 0, 4),
      child: Row(
        children: [
          SizedBox(width: _starWidth),
          Expanded(child: Text('Coin · market cap', style: style)),
          SizedBox(
            width: _sparkWidth,
            child: Text('7d', textAlign: TextAlign.center, style: style),
          ),
          SizedBox(
            width: _priceWidth,
            child: Text(
              'Price · 24h',
              textAlign: TextAlign.right,
              style: style,
            ),
          ),
          SizedBox(width: _bellWidth),
        ],
      ),
    );
  }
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
          style: TextStyle(color: appTextSecondary, fontSize: 12.5),
        ),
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
      child: Material(
        color: appSurface,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: Semantics(
          identifier: 'b_price_alerts',
          button: true,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(
                children: [
                  const Icon(
                    Icons.notifications_active_outlined,
                    color: appAccent,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      count == 1 ? '1 price alert' : '$count price alerts',
                      style: const TextStyle(fontSize: 14.5),
                    ),
                  ),
                  const Text(
                    'Manage',
                    style: TextStyle(
                      color: appAccent,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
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

class _MarketRow extends StatelessWidget {
  final MarketCoin coin;
  final bool favorite;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onFavorite;
  final VoidCallback onAlert;
  const _MarketRow({
    required this.coin,
    required this.favorite,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
    required this.onFavorite,
    required this.onAlert,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? appAccent.withValues(alpha: 0.12) : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: appBorder, width: 0.5)),
          ),
          child: Row(
            children: [
              SizedBox(
                width: _starWidth,
                child: Semantics(
                  identifier: 'iv_favorite',
                  label: favorite ? 'Remove favorite' : 'Add favorite',
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      favorite
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: favorite ? Colors.amber : appTextSecondary,
                      size: 22,
                    ),
                    onPressed: onFavorite,
                  ),
                ),
              ),
              CoinAvatar(symbol: coin.symbol, image: coin.image, size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        identifier: 'tv_coin_name',
                        child: Text(
                          coin.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${coin.symbol} · \$${formatCompact(coin.marketCap)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: appTextSecondary,
                          fontSize: 12.5,
                          fontFeatures: tabularFigures,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(
                width: _sparkWidth,
                height: 30,
                child: ExcludeSemantics(
                  child: CustomPaint(
                    painter: SparklinePainter(coin.sparkline7d),
                  ),
                ),
              ),
              SizedBox(
                width: _priceWidth,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        '\$${formatPrice(coin.price)}',
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          fontFeatures: tabularFigures,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    ChangeChip(percent: coin.change24h, fontSize: 12),
                  ],
                ),
              ),
              SizedBox(
                width: _bellWidth,
                child: Semantics(
                  identifier: 'iv_alert',
                  child: IconButton(
                    tooltip: 'Set price alert for ${coin.symbol}',
                    padding: EdgeInsets.zero,
                    icon: const Icon(
                      Icons.notifications_none,
                      color: appTextSecondary,
                      size: 21,
                    ),
                    onPressed: onAlert,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
