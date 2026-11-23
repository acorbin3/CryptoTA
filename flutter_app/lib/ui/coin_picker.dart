import 'package:flutter/material.dart';

import 'dialogs.dart';

import '../data/app_state.dart';
import '../data/models.dart';

/// Searchable list of every coin against USD, BTC and ETH.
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

  List<(Coin, String)> _pairs() {
    final q = _query.trim().toLowerCase();
    final out = <(Coin, String)>[];
    for (final coin in widget.state.coins) {
      for (final currency in AppState.currencies) {
        if (coin.symbol.toUpperCase() == currency) continue;
        final label = '${coin.symbol}/$currency'.toLowerCase();
        if (q.isEmpty ||
            label.contains(q) ||
            coin.name.toLowerCase().contains(q)) {
          out.add((coin, currency));
        }
      }
    }
    return out;
  }

  Widget _search() {
    return TextField(
      autocorrect: false,
      decoration: const InputDecoration(
        hintText: 'Search coins...',
        prefixIcon: Icon(Icons.search),
        isDense: true,
      ),
      onChanged: (v) => setState(() => _query = v),
    );
  }

  Widget _results(List<(Coin, String)> pairs) {
    final state = widget.state;
    if (pairs.isEmpty) {
      return const Center(
        child: Text('No coins match', style: TextStyle(color: Colors.white60)),
      );
    }
    return ListView.builder(
      itemCount: pairs.length,
      itemExtent: 46,
      itemBuilder: (context, i) {
        final (coin, currency) = pairs[i];
        final selected =
            coin.symbol == state.coinSymbol && currency == state.currency;
        return InkWell(
          onTap: () {
            state.selectPair(coin.symbol, currency);
            closeDialog(context);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Row(
              children: [
                Text(
                  '${coin.symbol.toUpperCase()}/$currency',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                    color: selected
                        ? Theme.of(context).colorScheme.primary
                        : Colors.white,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    coin.name,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: const TextStyle(color: Colors.white54, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final pairs = _pairs();
    // A short window (phone in landscape, or with the keyboard up) has no
    // room for a centred dialog with a title and buttons: use all of it.
    final media = MediaQuery.of(context);
    if (media.size.height - media.viewInsets.bottom < 520) {
      return Dialog.fullscreen(
        child: SafeArea(
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Cancel',
                    icon: const Icon(Icons.close),
                    onPressed: () => closeDialog(context),
                  ),
                  Expanded(child: _search()),
                  const SizedBox(width: 16),
                ],
              ),
              Expanded(child: _results(pairs)),
            ],
          ),
        ),
      );
    }
    return AlertDialog(
      title: const Text('Select coin'),
      contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
      content: SizedBox(
        width: 360,
        height: 440,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _search(),
            ),
            const SizedBox(height: 6),
            Expanded(child: _results(pairs)),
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
