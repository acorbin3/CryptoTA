/// Port of the Android app's `Backtester.kt`: preset strategies run through
/// ta4j's `TimeSeriesManager` semantics (one all-in long position at a time,
/// orders filled at the candle close, no fees).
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
  /// with a null exit.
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
  final _Strategy Function(List<double> close) build;
  const _Preset(this.name, this.description, this.build);
}

_Rule _up(List<double> first, List<double> second) =>
    (i, _) => crossedUp(first, second, i);

_Rule _down(List<double> first, List<double> second) =>
    (i, _) => crossedDown(first, second, i);

/// ta4j `StopLossRule` for a long position.
_Rule _stopLoss(List<double> close, double lossPercent) {
  final ratio = (100 - lossPercent) / 100;
  return (i, entryPrice) =>
      entryPrice != null && close[i] <= entryPrice * ratio;
}

final List<_Preset> _presets = [
  _Preset(
    'RSI 30/70',
    'Buy when RSI(14) drops below 30, sell when it rises above 70',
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
    (close) {
      final fast = sma(close, 9), slow = sma(close, 26);
      return _Strategy(_up(fast, slow), _down(fast, slow));
    },
  ),
  _Preset(
    'EMA 12/26 crossover',
    'Buy when EMA(12) crosses above EMA(26), sell on the cross back down',
    (close) {
      final fast = ema(close, 12), slow = ema(close, 26);
      return _Strategy(_up(fast, slow), _down(fast, slow));
    },
  ),
  _Preset(
    'MACD signal cross',
    'Buy when MACD(12,26) crosses above its 9-period signal line',
    (close) {
      final line = macd(close, 12, 26);
      final signal = ema(line, 9);
      return _Strategy(_up(line, signal), _down(line, signal));
    },
  ),
  _Preset(
    'Bollinger bounce',
    'Buy when price crosses below the lower band, sell at the middle band',
    (close) {
      final bands = bollinger(close, 20);
      return _Strategy(_down(close, bands.lower), _up(close, bands.middle));
    },
  ),
  _Preset(
    'SMA cross + 5% stop loss',
    'SMA 9/26 crossover, but also bail out on a 5% loss',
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
List<BacktestResult> runAllBacktests(List<Candle> candles) {
  if (candles.length < 30) return const [];
  final results = <BacktestResult>[];
  for (final preset in _presets) {
    try {
      results.add(_run(candles, preset));
    } catch (_) {
      // Kotlin logs and skips a preset that fails.
    }
  }
  final order = {for (var i = 0; i < results.length; i++) results[i]: i};
  results.sort((a, b) {
    final byProfit = b.profitPercent.compareTo(a.profitPercent);
    return byProfit != 0 ? byProfit : order[a]!.compareTo(order[b]!);
  });
  return results;
}

BacktestResult _run(List<Candle> candles, _Preset preset) {
  final close = closePrices(candles);
  final n = close.length;
  final strategy = preset.build(close);

  // TimeSeriesManager.run: BUY entries, one operation per bar at most.
  final closed = <(int, int)>[];
  int? openEntry;
  for (var i = 0; i < n; i++) {
    if (openEntry == null) {
      if (strategy.entry(i, null)) openEntry = i;
    } else if (strategy.exit(i, close[openEntry])) {
      closed.add((openEntry, i));
      openEntry = null;
    }
  }

  // TotalProfitCriterion
  var profit = 1.0;
  for (final (entry, exit) in closed) {
    profit *= close[exit] / close[entry];
  }
  // BuyAndHoldCriterion
  final buyHold = close[n - 1] / close[0];

  // MaximumDrawdownCriterion over ta4j's CashFlow.
  final cash = <double>[1];
  for (final (entry, exit) in closed) {
    final begin = entry + 1;
    while (cash.length < begin) {
      cash.add(cash.last);
    }
    final base = cash[entry];
    for (var i = begin < 1 ? 1 : begin; i <= exit; i++) {
      cash.add(base * (close[i] / close[entry]));
    }
  }
  while (cash.length < n) {
    cash.add(cash.last);
  }
  var maxDrawdown = 0.0, peak = 0.0;
  for (var i = 0; i < n; i++) {
    if (cash[i] > peak) peak = cash[i];
    final drawdown = peak == 0 ? double.nan : (peak - cash[i]) / peak;
    if (drawdown > maxDrawdown) maxDrawdown = drawdown;
  }

  var wins = 0;
  for (final (entry, exit) in closed) {
    if (close[exit] > close[entry]) wins++;
  }
  final winRate = closed.isEmpty ? 0.0 : wins / closed.length;
  final trades = <(int, int?)>[
    for (final (entry, exit) in closed) (entry, exit),
    if (openEntry != null) (openEntry, null),
  ];

  return BacktestResult(
    presetName: preset.name,
    description: preset.description,
    profitPercent: (profit - 1.0) * 100.0,
    buyHoldPercent: (buyHold - 1.0) * 100.0,
    maxDrawdownPercent: maxDrawdown * 100.0,
    winRatePercent: winRate * 100.0,
    tradeCount: trades.length,
    trades: trades,
  );
}
