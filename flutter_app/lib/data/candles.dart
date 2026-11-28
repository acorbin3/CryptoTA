import 'package:ta_core/candle.dart';

const _week = 7 * 24 * 60 * 60;

/// Weeks are aligned to Monday 00:00 UTC (the epoch began on a Thursday).
int _bucketOffset(int targetSeconds) =>
    targetSeconds == _week ? 4 * 24 * 60 * 60 : 0;

/// Rolls candles up into [targetSeconds]-wide candles aligned to the epoch.
/// Coinbase only serves 1m/5m/15m/1h/6h/1d, so the other periods are built
/// here.
List<Candle> aggregateCandles(List<Candle> source, int targetSeconds) {
  if (source.isEmpty) return [];
  final sourceSeconds = source.first.period;
  if (sourceSeconds <= 0 || targetSeconds <= sourceSeconds) {
    return List.of(source);
  }
  final offset = _bucketOffset(targetSeconds);
  final out = <Candle>[];
  int? bucket;
  double open = 0, high = 0, low = 0, close = 0, volume = 0;
  void flush() {
    if (bucket == null) return;
    out.add(
      Candle(
        time: bucket * targetSeconds + offset,
        period: targetSeconds,
        open: open,
        high: high,
        low: low,
        close: close,
        volume: volume,
      ),
    );
  }

  for (final c in source) {
    final b = ((c.time - offset) / targetSeconds).floor();
    if (b != bucket) {
      flush();
      bucket = b;
      open = c.open;
      high = c.high;
      low = c.low;
      volume = 0;
    }
    if (c.high > high) high = c.high;
    if (c.low < low) low = c.low;
    close = c.close;
    volume += c.volume;
  }
  flush();
  return out;
}

/// Turns CoinGecko `[timeMs, price]` points into [targetSeconds]-wide
/// candles. Each candle opens at the previous close; volume is the rolling
/// 24h volume at the end of the candle (CoinGecko has no per-candle volume).
List<Candle> buildCandlesFromSeries(
  List<List<num>> prices,
  List<List<num>> volumes,
  int targetSeconds,
) {
  final offset = _bucketOffset(targetSeconds);
  final out = <Candle>[];
  int? bucket;
  double open = 0, high = 0, low = 0, close = 0;
  var haveClose = false;
  var volumeIndex = 0;
  void flush() {
    if (bucket == null) return;
    final start = bucket * targetSeconds + offset;
    final endMs = (start + targetSeconds) * 1000.0;
    while (volumeIndex + 1 < volumes.length &&
        volumes[volumeIndex + 1][0] <= endMs) {
      volumeIndex++;
    }
    final volume = volumes.isEmpty || volumes[volumeIndex].length < 2
        ? 0.0
        : volumes[volumeIndex][1].toDouble();
    out.add(
      Candle(
        time: start,
        period: targetSeconds,
        open: open,
        high: high,
        low: low,
        close: close,
        volume: volume,
      ),
    );
  }

  for (final point in prices) {
    if (point.length < 2 || point[1] <= 0) continue;
    final price = point[1].toDouble();
    final b = ((point[0] / 1000 - offset) / targetSeconds).floor();
    if (b != bucket) {
      flush();
      bucket = b;
      open = haveClose ? close : price;
      high = open;
      low = open;
    }
    if (price > high) high = price;
    if (price < low) low = price;
    close = price;
    haveClose = true;
  }
  flush();
  return out;
}

/// Coinbase rows are `[time, low, high, open, close, volume]`, newest first.
/// Returns candles oldest first; each opens at the previous close so the
/// chart has no gaps, and zero-priced rows are dropped.
List<Candle> parseCoinbaseCandles(List<dynamic> rows, int granularity) {
  final sorted = rows.whereType<List>().where((r) => r.length >= 6).toList()
    ..sort((a, b) => (a[0] as num).compareTo(b[0] as num));
  final out = <Candle>[];
  int? lastTime;
  for (final r in sorted) {
    final time = (r[0] as num).toInt();
    if (time == lastTime) continue;
    final close = (r[4] as num).toDouble();
    final low = (r[1] as num).toDouble();
    if (close == 0 || low == 0) continue;
    var open = (r[3] as num).toDouble();
    var high = (r[2] as num).toDouble();
    var lo = low;
    if (out.isNotEmpty) {
      open = out.last.close;
      if (open > high) high = open;
      if (open < lo) lo = open;
    }
    out.add(
      Candle(
        time: time,
        period: granularity,
        open: open,
        high: high,
        low: lo,
        close: close,
        volume: (r[5] as num).toDouble(),
      ),
    );
    lastTime = time;
  }
  return out;
}

/// CoinGecko OHLC rows are `[timeMs(end), open, high, low, close]`.
List<Candle> parseGeckoOhlc(List<dynamic> rows, List<List<num>> volumes) {
  final valid = rows.whereType<List>().where((r) => r.length >= 5).toList();
  if (valid.isEmpty) return [];
  final periodMs = valid.length >= 2
      ? ((valid[1][0] as num) - (valid[0][0] as num)).toInt().clamp(
          60000,
          1 << 40,
        )
      : 30 * 60000;
  final period = periodMs ~/ 1000;
  final out = <Candle>[];
  var vi = 0;
  for (final r in valid) {
    final endMs = (r[0] as num).toDouble();
    final close = (r[4] as num).toDouble();
    final low = (r[3] as num).toDouble();
    if (close == 0 || low == 0) continue;
    var open = (r[1] as num).toDouble();
    var high = (r[2] as num).toDouble();
    var lo = low;
    if (out.isNotEmpty) {
      open = out.last.close;
      if (open > high) high = open;
      if (open < lo) lo = open;
    }
    while (vi + 1 < volumes.length && volumes[vi + 1][0] <= endMs) {
      vi++;
    }
    out.add(
      Candle(
        time: (endMs / 1000).round() - period,
        period: period,
        open: open,
        high: high,
        low: lo,
        close: close,
        volume: volumes.isEmpty || volumes[vi].length < 2
            ? 0
            : volumes[vi][1].toDouble(),
      ),
    );
  }
  return out;
}

/// Puts [older] candles in front of [current]. When the chart's candles are
/// rolled up from smaller ones, the oldest of [current] may have been built
/// from part of its time span, so [older] replaces it ([dropFirst]).
/// Candles of [older] that overlap what is kept are ignored.
List<Candle> prependOlderCandles(
  List<Candle> current,
  List<Candle> older, {
  required bool dropFirst,
}) {
  final kept = dropFirst && current.length > 1 ? current.sublist(1) : current;
  if (kept.isEmpty) return List.of(older);
  final head = [
    for (final c in older)
      if (c.time < kept.first.time) c,
  ];
  if (head.isEmpty) return current;
  // candles open at the previous close, so the join has no gap either
  final first = kept.first;
  final open = head.last.close;
  return [
    ...head,
    Candle(
      time: first.time,
      period: first.period,
      open: open,
      high: open > first.high ? open : first.high,
      low: open < first.low ? open : first.low,
      close: first.close,
      volume: first.volume,
    ),
    ...kept.skip(1),
  ];
}

/// A refresh returns only the newest candles. Keeps the earlier history
/// already in [existing] in front of [fresh]; if the two no longer overlap
/// (the app was away for a long time) the old history is dropped.
List<Candle> mergeRefreshedCandles(List<Candle> existing, List<Candle> fresh) {
  if (existing.isEmpty || fresh.isEmpty) return fresh;
  final from = fresh.first.time;
  if (existing.first.time >= from || existing.last.time < from) return fresh;
  return [
    for (final c in existing)
      if (c.time <= from) c,
    ...fresh.skip(1),
  ];
}
