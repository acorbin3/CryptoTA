/// One OHLCV candle. [time] is the candle's START in epoch seconds (UTC);
/// [period] is its length in seconds. ta4j's "end time" is time + period.
class Candle {
  final int time;
  final int period;
  final double open;
  final double high;
  final double low;
  final double close;
  final double volume;

  const Candle({
    required this.time,
    required this.period,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.volume,
  });

  int get endTime => time + period;

  Candle copyWith({double? high, double? low, double? close, double? volume}) =>
      Candle(
        time: time,
        period: period,
        open: open,
        high: high ?? this.high,
        low: low ?? this.low,
        close: close ?? this.close,
        volume: volume ?? this.volume,
      );
}

/// One plotted output of an overlay. [values] has one slot per candle
/// (null = nothing to draw there). [shift] moves the whole line right
/// (positive) or left (negative) by that many candles when drawn.
class TaLine {
  final List<double?> values;
  final int shift;
  const TaLine(this.values, {this.shift = 0});
}
