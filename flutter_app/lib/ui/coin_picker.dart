import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import 'dialogs.dart';
import 'theme.dart';

Future<void> showCoinPicker(BuildContext context, AppState state) {
  return showDialog<void>(
    context: context,
    builder: (context) => _CoinPickerDialog(state: state),
  );
}

class _CoinPickerDialog extends StatefulWidget {
  final AppState state;
  const _CoinPickerDialog({required this.state});

  @override
  State<_CoinPickerDialog> createState() => _CoinPickerDialogState();
}

class _CoinPickerDialogState extends State<_CoinPickerDialog> {
  String _query = '';

  /// What the coin is priced in. Chosen once here, not once per coin.
  late String _currency = widget.state.currency;

  /// Matching coins, favourites first, each group in market-cap order.
  List<Coin> _coins() {
    final state = widget.state;
    final q = _query.trim().toLowerCase();
    final matches = [
      for (final coin in state.coins)
        if (coin.symbol.toUpperCase() != _currency &&
            (q.isEmpty ||
                coin.symbol.contains(q) ||
                coin.name.toLowerCase().contains(q)))
          coin,
    ];
    bool fav(Coin c) => state.favorites.contains(c.symbol.toUpperCase());
    return [...matches.where(fav), ...matches.where((c) => !fav(c))];
  }

  Widget _search() {
    return TextField(
      autocorrect: false,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Search coins...',
        prefixIcon: const Icon(Icons.search, size: 20),
        isDense: true,
        filled: true,
        fillColor: appBackground,
        contentPadding: const EdgeInsets.symmetric(vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
      ),
      onChanged: (v) => setState(() => _query = v),
    );
  }

  Widget _quoteToggle() {
    return Row(
      children: [
        const Text(
          'Priced in',
          style: TextStyle(color: appTextSecondary, fontSize: 13),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            segments: [
              for (final c in AppState.currencies)
                ButtonSegment(
                  value: c,
                  label: Semantics(identifier: 'quote_$c', child: Text(c)),
                ),
            ],
            selected: {_currency},
            onSelectionChanged: (s) => setState(() => _currency = s.first),
          ),
        ),
      ],
    );
  }

  Widget _results(List<Coin> coins) {
    final state = widget.state;
    if (coins.isEmpty) {
      return const Center(
        child: Text(
          'No coins match',
          style: TextStyle(color: appTextSecondary),
        ),
      );
    }
    final images = {
      for (final m in state.markets ?? const <MarketCoin>[])
        m.symbol.toLowerCase(): m.image,
    };
    return ListView.builder(
      itemCount: coins.length,
      itemExtent: 52,
      itemBuilder: (context, i) {
        final coin = coins[i];
        final symbol = coin.symbol.toUpperCase();
        final selected =
            coin.symbol == state.coinSymbol && _currency == state.currency;
        final favorite = state.favorites.contains(symbol);
        return Semantics(
          identifier: 'coin_row_${coin.symbol}',
          button: true,
          selected: selected,
          child: InkWell(
            onTap: () {
              state.selectPair(coin.symbol, _currency);
              closeDialog(context);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  CoinAvatar(
                    symbol: coin.symbol,
                    image: images[coin.symbol],
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    symbol,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: selected ? appAccent : appText,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      coin.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: appTextSecondary,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                  if (favorite)
                    const Padding(
                      padding: EdgeInsets.only(left: 6),
                      child: Icon(
                        Icons.star_rounded,
                        color: Colors.amber,
                        size: 18,
                      ),
                    ),
                  if (selected)
                    const Padding(
                      padding: EdgeInsets.only(left: 6),
                      child: Icon(Icons.check, color: appAccent, size: 20),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final coins = _coins();
    final media = MediaQuery.of(context);
    // Little height left (phone on its side, or the keyboard up): use it all.
    if (media.size.height - media.viewInsets.bottom < 560) {
      return Dialog.fullscreen(
        backgroundColor: appSurface,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 16, 0),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Cancel',
                      icon: const Icon(Icons.close),
                      onPressed: () => closeDialog(context),
                    ),
                    Expanded(child: _search()),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 16, 4),
                child: _quoteToggle(),
              ),
              Expanded(child: _results(coins)),
            ],
          ),
        ),
      );
    }
    return AlertDialog(
      title: const Text('Select coin'),
      contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
      content: SizedBox(
        width: 380,
        height: 460,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _search(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
              child: _quoteToggle(),
            ),
            Expanded(child: _results(coins)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => closeDialog(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
