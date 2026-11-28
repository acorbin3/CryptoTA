import 'package:flutter/material.dart';

import '../chart/painters.dart';
import '../data/analytics.dart';
import '../data/app_state.dart';
import 'package:ta_core/backtester.dart';
import 'dialogs.dart';
import 'theme.dart';

String _pct(double v) => '${v >= 0 ? '+' : ''}${v.toStringAsFixed(2)}%';
Color _pctColor(double v) => v < 0 ? downColor : upColor;

String _feeLabel(double fee) => fee == 0 ? 'No fee' : '${_trim(fee)}%';
String _trim(double v) => v.toString().replaceFirst(RegExp(r'\.0$'), '');

String _caveat(double fee) =>
    'Results on past prices, '
    '${fee == 0 ? 'without fees' : 'with a ${_trim(fee)}% fee on every buy and sell'}. '
    'Orders fill at the next candle\'s open. '
    'They do not predict future results.';

/// Runs every preset strategy against the candles on screen and shows a
/// ranked scoreboard.
Future<void> showBacktestDialog(BuildContext context, AppState state) async {
  if (state.runBacktests().isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Not enough chart data to backtest')),
    );
    return;
  }
  final pageContext = context;
  const numbers = TextStyle(
    fontSize: 14.5,
    fontWeight: FontWeight.w600,
    fontFeatures: tabularFigures,
  );
  const caption = TextStyle(color: appTextSecondary, fontSize: 12);
  await showDialog<void>(
    context: context,
    // a table of numbers: beyond this the returns wrap onto two lines
    builder: (context) => MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: StatefulBuilder(
        builder: (context, setState) {
          // run again whenever the fee changes
          final results = state.runBacktests();
          if (results.isEmpty) return const SizedBox.shrink();
          final buyHold = results.first.buyHoldPercent;
          return AlertDialog(
            title: Text(
              'Backtest · ${state.pairLabel} ${state.interval.label}',
            ),
            contentPadding: const EdgeInsets.only(top: 10),
            content: SizedBox(
              width: 380,
              child: ListView(
                shrinkWrap: true,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: appBackground,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Buy & hold on this chart',
                              style: TextStyle(fontSize: 14),
                            ),
                          ),
                          Text(
                            _pct(buyHold),
                            style: numbers.copyWith(color: _pctColor(buyHold)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 12, 0),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Fee per buy or sell',
                            style: TextStyle(fontSize: 14),
                          ),
                        ),
                        Semantics(
                          identifier: 'dd_backtest_fee',
                          child: DropdownButton<double>(
                            value: state.backtestFee,
                            underline: const SizedBox.shrink(),
                            style: numbers.copyWith(color: appText),
                            items: [
                              for (final fee in AppState.backtestFeeChoices)
                                DropdownMenuItem(
                                  value: fee,
                                  child: Text(_feeLabel(fee)),
                                ),
                            ],
                            onChanged: (fee) {
                              if (fee == null) return;
                              state.setBacktestFee(fee);
                              setState(() {});
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(24, 4, 24, 2),
                    child: Row(
                      children: [
                        Expanded(child: Text('Strategy', style: caption)),
                        SizedBox(
                          width: 46,
                          child: Text(
                            'Trades',
                            textAlign: TextAlign.right,
                            style: caption,
                          ),
                        ),
                        SizedBox(
                          width: 76,
                          child: Text(
                            'Return',
                            textAlign: TextAlign.right,
                            style: caption,
                          ),
                        ),
                        SizedBox(width: 20),
                      ],
                    ),
                  ),
                  for (var i = 0; i < results.length; i++)
                    InkWell(
                      onTap: () {
                        if (!closeDialog(context)) return;
                        Analytics.log('view_backtest_result', {
                          'strategy': results[i].presetName,
                        });
                        _showResult(
                          pageContext,
                          state,
                          results[i],
                          state.backtestFee,
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 11, 10, 11),
                        child: Row(
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      results[i].presetName,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 14.5),
                                    ),
                                  ),
                                  if (i == 0 && results[i].profitPercent > 0)
                                    const _Badge('Best'),
                                ],
                              ),
                            ),
                            SizedBox(
                              width: 46,
                              child: Text(
                                '${results[i].tradeCount}',
                                textAlign: TextAlign.right,
                                style: numbers.copyWith(
                                  color: appTextSecondary,
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 76,
                              child: Text(
                                _pct(results[i].profitPercent),
                                textAlign: TextAlign.right,
                                style: numbers.copyWith(
                                  color: _pctColor(results[i].profitPercent),
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right,
                              color: appTextSecondary,
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                    child: Text(_caveat(state.backtestFee), style: caption),
                  ),
                ],
              ),
            ),
            actions: [
              if (state.tradeMarkers != null)
                TextButton(
                  onPressed: () {
                    if (closeDialog(context)) state.showTrades(null);
                  },
                  child: const Text('Clear chart markers'),
                ),
              TextButton(
                onPressed: () => closeDialog(context),
                child: const Text('Close'),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _Badge extends StatelessWidget {
  final String text;
  const _Badge(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 8),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: appAccent.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: appAccent,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  const _Tile(this.label, this.value, {this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: appBackground,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: appTextSecondary, fontSize: 12),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              color: color ?? appText,
              fontSize: 17,
              fontWeight: FontWeight.w700,
              fontFeatures: tabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _showResult(
  BuildContext context,
  AppState state,
  BacktestResult r,
  double fee,
) {
  Widget pair(Widget a, Widget b) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Expanded(child: a),
        const SizedBox(width: 8),
        Expanded(child: b),
      ],
    ),
  );
  final verdictColor = r.beatBuyHold ? upColor : appTextSecondary;
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(r.presetName),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                r.description,
                style: const TextStyle(color: appTextSecondary, fontSize: 13.5),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: verdictColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  r.beatBuyHold ? 'Beat buy & hold' : 'Did not beat buy & hold',
                  style: TextStyle(
                    color: verdictColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              pair(
                _Tile(
                  'Strategy profit',
                  _pct(r.profitPercent),
                  color: _pctColor(r.profitPercent),
                ),
                _Tile(
                  'Buy & hold',
                  _pct(r.buyHoldPercent),
                  color: _pctColor(r.buyHoldPercent),
                ),
              ),
              pair(
                _Tile(
                  'Max drawdown',
                  '${r.maxDrawdownPercent.toStringAsFixed(2)}%',
                ),
                _Tile(
                  'Winning trades',
                  '${r.winRatePercent.toStringAsFixed(0)}% of ${r.tradeCount}',
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _caveat(fee),
                style: const TextStyle(color: appTextSecondary, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => closeDialog(context),
          child: const Text('Close'),
        ),
        FilledButton(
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
