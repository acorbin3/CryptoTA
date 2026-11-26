import 'package:flutter/material.dart';

import 'dialogs.dart';

import '../data/analytics.dart';
import '../data/app_state.dart';
import '../ta/backtester.dart';

String _pct(double v) => '${v >= 0 ? '+' : ''}${v.toStringAsFixed(2)}%';

/// Runs every preset strategy against the candles on screen and shows a
/// ranked scoreboard.
Future<void> showBacktestDialog(BuildContext context, AppState state) async {
  final results = state.runBacktests();
  if (results.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Not enough chart data to backtest')),
    );
    return;
  }
  final buyHold = results.first.buyHoldPercent;
  final pageContext = context;
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(
        '${state.pairLabel} on this chart — buy & hold ${_pct(buyHold)}. '
        'Tap a strategy for details:',
        style: const TextStyle(fontSize: 16),
      ),
      contentPadding: const EdgeInsets.only(top: 8),
      content: SizedBox(
        width: 360,
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 4),
              child: Text(
                'Results on past prices, without fees. '
                'They do not predict future results.',
                style: TextStyle(color: Colors.white60, fontSize: 12.5),
              ),
            ),
            for (var i = 0; i < results.length; i++)
              ListTile(
                dense: true,
                title: Text(
                  '${i == 0 && results[i].profitPercent > 0 ? '🏆 ' : ''}'
                  '${results[i].presetName}   ${_pct(results[i].profitPercent)}'
                  '  (${results[i].tradeCount} trades)',
                  style: const TextStyle(fontSize: 14.5),
                ),
                onTap: () {
                  if (!closeDialog(context)) return;
                  Analytics.log('view_backtest_result', {
                    'strategy': results[i].presetName,
                  });
                  _showResult(pageContext, state, results[i]);
                },
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            if (closeDialog(context)) state.showTrades(null);
          },
          child: const Text('Clear chart markers'),
        ),
      ],
    ),
  );
}

Future<void> _showResult(
  BuildContext context,
  AppState state,
  BacktestResult r,
) {
  final verdict = r.beatBuyHold ? 'BEAT buy & hold' : 'did NOT beat buy & hold';
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(r.presetName),
      content: Text(
        '${r.description}\n\n'
        'Strategy profit: ${_pct(r.profitPercent)}\n'
        'Buy & hold: ${_pct(r.buyHoldPercent)}\n'
        '=> ${r.presetName} $verdict\n\n'
        'Max drawdown: ${r.maxDrawdownPercent.toStringAsFixed(2)}%\n'
        'Trades: ${r.tradeCount} (${r.winRatePercent.toStringAsFixed(0)}% profitable)\n\n'
        'No fees/slippage included. Past performance predicts nothing.',
      ),
      actions: [
        TextButton(
          onPressed: () => closeDialog(context),
          child: const Text('Close'),
        ),
        TextButton(
          onPressed: () {
            if (closeDialog(context)) {
              Analytics.log('show_backtest_trades', {'strategy': r.presetName});
              state.showTrades(r.trades);
            }
          },
          child: const Text('Show trades on chart'),
        ),
      ],
    ),
  );
}
