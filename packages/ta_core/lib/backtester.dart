/// Preset strategies, each run as one all-in long position at a time.
///
/// A rule is judged on a candle's close and the order fills at the NEXT
/// candle's open, which is the first price anyone could really have traded
/// at. Each buy and each sell pays the fee. Rules are not consulted until
/// their indicators have a full window behind them, and a position still
/// open at the end is valued at the last close.
library;

import 'candle.dart';
import 'indicators.dart';

class BacktestResult {
  final String presetName;
  final String description;
  final double profitPercent;
  final double buyHoldPercent;
  final double maxDrawdownPercent;
  final double winRatePercent;

  /// Closed trades plus the still-open one, if any.
  final int tradeCount;

  /// (entryIndex, exitIndex) per closed trade, then a possible open entry
  /// with a null exit. The indexes are the candles the orders filled on.
  final List<(int, int?)> trades;

  const BacktestResult({
    required this.presetName,
    required this.description,
    required this.profitPercent,
    required this.buyHoldPercent,
    required this.maxDrawdownPercent,
    required this.winRatePercent,
    required this.tradeCount,
    required this.trades,
  });

  bool get beatBuyHold => profitPercent > buyHoldPercent;
}

/// `rule(index, entryPrice)`; entryPrice is the open trade's entry price, or
/// null when no trade is open.
typedef _Rule = bool Function(int index, double? entryPrice);

class _Strategy {
  final _Rule entry;
  final _Rule exit;
  const _Strategy(this.entry, this.exit);
}

class _Preset {
  final String name;
  final String description;

  /// Candles the indicators need before their values mean anything; the
  /// rules are first consulted on the candle after these.
  final int warmUp;
  final _Strategy Function(List<double> close) build;
  const _Preset(this.name, this.description, this.warmUp, this.build);
}

_Rule _up(List<double> first, List<double> second) =>
    (i, _) => crossedUp(first, second, i);

_Rule _down(List<double> first, List<double> second) =>
    (i, _) => crossedDown(first, second, i);

/// Sell once the close is [lossPercent] below the price paid.
_Rule _stopLoss(List<double> close, double lossPercent) {
  final ratio = (100 - lossPercent) / 100;
  return (i, entryPrice) =>
      entryPrice != null && close[i] <= entryPrice * ratio;
}

final List<_Preset> _presets = [
  _Preset(
    'RSI 30/70',
    'Buy when RSI(14) drops below 30, sell when it rises above 70',
    15,
    (close) {
      final r = rsi(close, 14);
      return _Strategy(
        _down(r, constantSeries(close.length, 30)),
        _up(r, constantSeries(close.length, 70)),
      );
    },
  ),
  _Preset(
    'SMA 9/26 crossover',
    'Buy when SMA(9) crosses above SMA(26), sell on the cross back down',
    26,
    (close) {
      final fast = sma(close, 9), slow = sma(close, 26);
      return _Strategy(_up(fast, slow), _down(fast, slow));
    },
  ),
  _Preset(
    'EMA 12/26 crossover',
    'Buy when EMA(12) crosses above EMA(26), sell on the cross back down',
    26,
    (close) {
      final fast = ema(close, 12), slow = ema(close, 26);
      return _Strategy(_up(fast, slow), _down(fast, slow));
    },
  ),
  _Preset(
    'MACD signal cross',
    'Buy when MACD(12,26) crosses above its 9-period signal line',
    35,
    (close) {
      final line = macd(close, 12, 26);
      final signal = ema(line, 9);
      return _Strategy(_up(line, signal), _down(line, signal));
    },
  ),
  _Preset(
    'Bollinger bounce',
    'Buy when price crosses below the lower band, sell at the middle band',
    20,
    (close) {
      final bands = bollinger(close, 20);
      return _Strategy(_down(close, bands.lower), _up(close, bands.middle));
    },
  ),
  _Preset(
    'SMA cross + 5% stop loss',
    'SMA 9/26 crossover, but also bail out on a 5% loss',
    26,
    (close) {
      final fast = sma(close, 9), slow = sma(close, 26);
      final crossDown = _down(fast, slow);
      final stop = _stopLoss(close, 5);
      return _Strategy(
        _up(fast, slow),
        (i, e) => crossDown(i, e) || stop(i, e),
      );
    },
  ),
];

/// Runs every preset and returns the results ranked best profit first
/// (ties keep preset order). Empty when there are fewer than 30 candles.
/// [feePercent] is charged on the value of every buy and every sell.
List<BacktestResult> runAllBacktests(
  List<Candle> candles, {
  double feePercent = 0,
}) {
  if (candles.length < 30) return const [];
  final results = <BacktestResult>[];
  for (final preset in _presets) {
    try {
      results.add(_run(candles, preset, feePercent));
    } catch (_) {
      // a preset that fails is left out rather than sinking the rest
    }
  }
  final order = {for (var i = 0; i < results.length; i++) results[i]: i};
  results.sort((a, b) {
    final byProfit = b.profitPercent.compareTo(a.profitPercent);
    return byProfit != 0 ? byProfit : order[a]!.compareTo(order[b]!);
  });
  return results;
}

BacktestResult _run(List<Candle> candles, _Preset preset, double feePercent) {
  final close = closePrices(candles);
  final open = openPrices(candles);
  final n = close.length;
  final strategy = preset.build(close);
  final fee = feePercent.isFinite ? feePercent.clamp(0, 100) / 100 : 0.0;
  final keep = 1 - fee;

  // [cash] is the account while flat; while a trade is open it is what was
  // put into it (after the buy fee) and [equity] tracks its value.
  var cash = 1.0;
  final equity = List<double>.filled(n, 1);
  final closed = <(int, int)>[];
  var wins = 0;
  int? openEntry;
  var entryPrice = 0.0, cashBeforeEntry = 1.0;
  var orderPending = false;
  for (var i = 0; i < n; i++) {
    if (orderPending) {
      orderPending = false;
      if (openEntry == null) {
        // a price of zero cannot be bought
        if (open[i] > 0 && open[i].isFinite) {
          openEntry = i;
          entryPrice = open[i];
          cashBeforeEntry = cash;
          cash *= keep;
        }
      } else {
        cash *= open[i] / entryPrice * keep;
        if (cash > cashBeforeEntry) wins++;
        closed.add((openEntry, i));
        openEntry = null;
      }
    }
    equity[i] = openEntry == null ? cash : cash * close[i] / entryPrice;
    // the last candle has no next open to fill on
    if (i >= preset.warmUp && i < n - 1) {
      orderPending = openEntry == null
          ? strategy.entry(i, null)
          : strategy.exit(i, entryPrice);
    }
  }

  // buying at the first close and holding, paying the fee once
  final buyHold = close[0] > 0 ? close[n - 1] / close[0] * keep : 1.0;

  var maxDrawdown = 0.0, peak = 0.0;
  for (var i = 0; i < n; i++) {
    if (equity[i] > peak) peak = equity[i];
    final drawdown = peak == 0 ? 0.0 : (peak - equity[i]) / peak;
    if (drawdown > maxDrawdown) maxDrawdown = drawdown;
  }

  final winRate = closed.isEmpty ? 0.0 : wins / closed.length;
  final trades = <(int, int?)>[
    for (final (entry, exit) in closed) (entry, exit),
    if (openEntry != null) (openEntry, null),
  ];

  return BacktestResult(
    presetName: preset.name,
    description: preset.description,
    profitPercent: (equity[n - 1] - 1.0) * 100.0,
    buyHoldPercent: (buyHold - 1.0) * 100.0,
    maxDrawdownPercent: maxDrawdown * 100.0,
    winRatePercent: winRate * 100.0,
    tradeCount: trades.length,
    trades: trades,
  );
}
