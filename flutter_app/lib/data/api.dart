import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'package:ta_core/candle.dart';
import 'candles.dart';
import 'models.dart';

class CandleLoad {
  final List<Candle> candles;
  final String source;
  const CandleLoad(this.candles, this.source);
}

/// Network + disk cache. Coinbase Exchange is the primary candle source;
/// CoinGecko's free tier (heavily rate limited) covers everything else.
class Api {
  Api._();
  static final Api instance = Api._();

  static const _gecko = 'https://api.coingecko.com/api/v3';
  static const _coinbase = 'https://api.exchange.coinbase.com';
  static const _memCacheMs = 60 * 1000;
  static const _priceCacheMs = 30 * 1000;

  final http.Client _client = http.Client();
  Directory? _cacheDir;
  int lastStatus = 0;

  final Map<String, (int, List<Candle>)> _candleCache = {};
  final Map<String, (int, Map<String, double>)> _priceCache = {};
  final Set<String> _cbMissing = {};

  int get _now => DateTime.now().millisecondsSinceEpoch;

  Future<Directory?> _dir() async {
    if (_cacheDir != null) return _cacheDir;
    try {
      _cacheDir = await getApplicationCacheDirectory();
    } catch (_) {}
    return _cacheDir;
  }

  Future<File?> _cacheFile(String key) async {
    final dir = await _dir();
    if (dir == null) return null;
    final safe = key.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
    return File('${dir.path}/api_$safe.json');
  }

  Future<void> writeCache(String key, String body) async {
    try {
      await (await _cacheFile(key))?.writeAsString(body, flush: true);
    } catch (_) {}
  }

  Future<String?> readCache(String key) async {
    try {
      final f = await _cacheFile(key);
      if (f != null && await f.exists()) return await f.readAsString();
    } catch (_) {}
    return null;
  }

  Future<int> cacheAgeMs(String key) async {
    try {
      final f = await _cacheFile(key);
      if (f != null && await f.exists()) {
        return _now - (await f.lastModified()).millisecondsSinceEpoch;
      }
    } catch (_) {}
    return 1 << 62;
  }

  /// GET returning the body on HTTP 200, else null. One retry on 429.
  Future<String?> getJson(String url, {bool retry429 = true}) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final res = await _client
            .get(
              Uri.parse(url),
              headers: const {
                'Accept': 'application/json',
                'User-Agent': 'CryptoTA',
              },
            )
            .timeout(const Duration(seconds: 15));
        lastStatus = res.statusCode;
        if (res.statusCode == 200) return res.body;
        debugPrint('Request failed (${res.statusCode}): $url');
        if (res.statusCode == 429 && attempt == 0 && retry429) {
          await Future<void>.delayed(const Duration(seconds: 4));
          continue;
        }
        return null;
      } catch (e) {
        lastStatus = 0;
        debugPrint('Request error for $url: $e');
        return null;
      }
    }
    return null;
  }

  Future<String?> _getJsonCached(String url, String cacheKey) async {
    final body = await getJson(url);
    if (body != null) {
      unawaited(writeCache(cacheKey, body));
      return body;
    }
    return readCache(cacheKey);
  }

  // ---------------------------------------------------------------- catalog

  /// Coin catalog without the network: the slim on-disk copy if present,
  /// else the snapshot bundled with the app. Takes a few milliseconds.
  Future<List<Coin>> loadCatalogFast() async {
    final body =
        await readCache('catalog') ??
        await rootBundle.loadString('assets/coins_seed.json');
    return parseCatalog(body);
  }

  static List<Coin> parseCatalog(String body) {
    try {
      final seen = <String>{};
      final out = <Coin>[];
      for (final e in jsonDecode(body) as List) {
        final id = e['id'] as String?;
        final symbol = (e['symbol'] as String?)?.toLowerCase();
        if (id == null || symbol == null || !seen.add(symbol)) continue;
        out.add(
          Coin(
            id,
            symbol,
            (e['name'] as String?) ?? symbol,
            (e['market_cap_rank'] as num?)?.toInt() ?? 0,
          ),
        );
      }
      return out;
    } catch (e) {
      debugPrint('Failed to parse coin catalog: $e');
      return [];
    }
  }

  // ---------------------------------------------------------------- markets

  static List<MarketCoin> parseMarkets(String body) {
    try {
      final out = <MarketCoin>[];
      for (final m in jsonDecode(body) as List) {
        final id = m['id'] as String?;
        final symbol = m['symbol'] as String?;
        if (id == null || symbol == null) continue;
        double d(String k) => (m[k] as num?)?.toDouble() ?? 0;
        final spark =
            (m['sparkline_in_7d']?['price'] as List?)
                ?.whereType<num>()
                .map((e) => e.toDouble())
                .toList() ??
            const <double>[];
        out.add(
          MarketCoin(
            id: id,
            symbol: symbol.toUpperCase(),
            name: (m['name'] as String?) ?? symbol,
            image: m['image'] as String?,
            rank: (m['market_cap_rank'] as num?)?.toInt() ?? 0,
            price: d('current_price'),
            marketCap: d('market_cap'),
            volume24h: d('total_volume'),
            supply: m['total_supply'] != null
                ? d('total_supply')
                : d('circulating_supply'),
            change24h: d('price_change_percentage_24h_in_currency'),
            change7d: d('price_change_percentage_7d_in_currency'),
            sparkline7d: spark,
          ),
        );
      }
      return out;
    } catch (e) {
      debugPrint('Failed to parse markets: $e');
      return [];
    }
  }

  Future<List<MarketCoin>?> loadMarketsFromCache() async {
    final body = await readCache('markets');
    if (body == null) return null;
    final list = await compute(parseMarkets, body);
    return list.isEmpty ? null : list;
  }

  Future<int> marketsCacheAgeMs() => cacheAgeMs('markets');

  /// Top 250 coins with prices and 7-day sparklines in one request. Also
  /// refreshes the slim catalog on disk.
  Future<List<MarketCoin>?> fetchMarkets() async {
    final body = await getJson(
      '$_gecko/coins/markets?vs_currency=usd&order=market_cap_desc'
      '&per_page=250&page=1&sparkline=true&price_change_percentage=24h,7d',
      retry429: false,
    );
    if (body == null) return null;
    final list = await compute(parseMarkets, body);
    if (list.isEmpty) return null;
    await writeCache('markets', body);
    await writeCache(
      'catalog',
      jsonEncode([
        for (final m in list)
          {
            'id': m.id,
            'symbol': m.symbol.toLowerCase(),
            'name': m.name,
            'market_cap_rank': m.rank,
          },
      ]),
    );
    return list;
  }

  // ---------------------------------------------------------------- candles

  Future<CandleLoad> fetchCandles(
    Coin coin,
    String currency,
    ChartInterval interval,
  ) async {
    final cur = currency.toLowerCase();
    if (const ['usd', 'btc', 'eur'].contains(cur)) {
      final product = '${coin.symbol.toUpperCase()}-${cur.toUpperCase()}';
      final raw = await _coinbaseCandles(product, interval);
      final candles = aggregateCandles(raw, interval.seconds);
      if (candles.length >= 10) return CandleLoad(candles, 'Coinbase');
    }
    final id = coin.id;
    final List<Candle> candles;
    switch (interval) {
      case ChartInterval.m1:
      case ChartInterval.m3:
      case ChartInterval.m5:
        candles = await _geckoSeries(id, cur, 1, 300);
      case ChartInterval.m15:
        candles = await _geckoSeries(id, cur, 1, interval.seconds);
      case ChartInterval.m30:
        candles = await _geckoOhlc(id, cur, 1);
      case ChartInterval.h1:
        candles = await _geckoSeries(id, cur, 14, interval.seconds);
      case ChartInterval.h2:
        candles = await _geckoSeries(id, cur, 30, interval.seconds);
      case ChartInterval.h4:
        candles = await _geckoOhlc(id, cur, 30);
      case ChartInterval.h6:
      case ChartInterval.h12:
      case ChartInterval.d1:
        candles = await _geckoSeries(id, cur, 90, interval.seconds);
      case ChartInterval.d3:
      case ChartInterval.w1:
        candles = await _geckoSeries(id, cur, 365, interval.seconds);
    }
    return CandleLoad(candles, 'CoinGecko');
  }

  /// Coinbase candles for [interval] that end before [before] (epoch
  /// seconds): the page of history to the left of what the chart has.
  /// Empty when there is no earlier history, null when the request failed.
  Future<List<Candle>?> fetchOlderCandles(
    Coin coin,
    String currency,
    ChartInterval interval,
    int before,
  ) async {
    final product = '${coin.symbol.toUpperCase()}-${currency.toUpperCase()}';
    final g = interval.cbGranularity;
    final pages = (interval.seconds / g).ceil().clamp(1, 4);
    final requests = <Future<String?>>[];
    var end = before - g;
    for (var p = 0; p < pages; p++) {
      final start = end - 299 * g;
      requests.add(
        getJson(
          '$_coinbase/products/$product/candles?granularity=$g'
          '&start=${_iso(start)}&end=${_iso(end)}',
        ),
      );
      end = start - g;
    }
    final bodies = await Future.wait(requests);
    if (bodies.first == null) return null;
    final rows = <dynamic>[];
    for (final body in bodies) {
      if (body == null) continue;
      try {
        rows.addAll(jsonDecode(body) as List);
      } catch (_) {}
    }
    final raw = parseCoinbaseCandles(rows, g);
    if (raw.isEmpty) return [];
    final candles = aggregateCandles(raw, interval.seconds);
    // a rolled-up candle whose first small candles were not fetched is
    // incomplete; the next page will bring it whole
    if (candles.length > 1 && candles.first.time != raw.first.time) {
      candles.removeAt(0);
    }
    return candles;
  }

  List<Candle>? _cached(String key) {
    final hit = _candleCache[key];
    if (hit != null && _now - hit.$1 < _memCacheMs) return hit.$2;
    return null;
  }

  /// Coinbase returns at most 300 candles per request. Periods that are
  /// rolled up from smaller candles fetch extra pages so the chart still has
  /// a useful amount of history.
  Future<List<Candle>> _coinbaseCandles(
    String product,
    ChartInterval interval,
  ) async {
    if (_cbMissing.contains(product)) return [];
    final g = interval.cbGranularity;
    final pages = (interval.seconds / g).ceil().clamp(1, 4);
    final key = 'cb_${product}_${g}_$pages';
    final hit = _cached(key);
    if (hit != null) return hit;

    final first = await getJson(
      '$_coinbase/products/$product/candles?granularity=$g',
    );
    if (first == null) {
      if (lastStatus == 404) _cbMissing.add(product);
      final cached = await readCache(key);
      if (cached == null) return [];
      return _parseCb(cached, g);
    }
    final rows = <dynamic>[];
    try {
      rows.addAll(jsonDecode(first) as List);
    } catch (_) {
      return [];
    }
    if (pages > 1 && rows.isNotEmpty) {
      var oldest = rows
          .whereType<List>()
          .map((r) => (r[0] as num).toInt())
          .reduce((a, b) => a < b ? a : b);
      final extra = <Future<String?>>[];
      for (var p = 1; p < pages; p++) {
        final end = oldest - g;
        final start = end - 299 * g;
        extra.add(
          getJson(
            '$_coinbase/products/$product/candles?granularity=$g'
            '&start=${_iso(start)}&end=${_iso(end)}',
          ),
        );
        oldest = start;
      }
      for (final body in await Future.wait(extra)) {
        if (body == null) continue;
        try {
          rows.addAll(jsonDecode(body) as List);
        } catch (_) {}
      }
    }
    final candles = parseCoinbaseCandles(rows, g);
    if (candles.isNotEmpty) {
      _candleCache[key] = (_now, candles);
      unawaited(writeCache(key, jsonEncode(rows)));
    }
    return candles;
  }

  List<Candle> _parseCb(String body, int g) {
    try {
      return parseCoinbaseCandles(jsonDecode(body) as List, g);
    } catch (_) {
      return [];
    }
  }

  static String _iso(int epochSeconds) => DateTime.fromMillisecondsSinceEpoch(
    epochSeconds * 1000,
    isUtc: true,
  ).toIso8601String();

  static List<List<num>> _pairs(dynamic v) => [
    for (final e in (v as List? ?? const []))
      if (e is List && e.length >= 2 && e[0] is num && e[1] is num)
        [e[0] as num, e[1] as num],
  ];

  Future<Map<String, dynamic>?> _marketChart(
    String id,
    String cur,
    int days,
  ) async {
    final body = await _getJsonCached(
      '$_gecko/coins/$id/market_chart?vs_currency=$cur&days=$days',
      'vol_${id}_${cur}_$days',
    );
    if (body == null) return null;
    try {
      return jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<List<Candle>> _geckoSeries(
    String id,
    String cur,
    int days,
    int targetSeconds,
  ) async {
    final key = '$id/$cur/series/$days/$targetSeconds';
    final hit = _cached(key);
    if (hit != null) return hit;
    final chart = await _marketChart(id, cur, days);
    if (chart == null) return [];
    final candles = buildCandlesFromSeries(
      _pairs(chart['prices']),
      _pairs(chart['total_volumes']),
      targetSeconds,
    );
    if (candles.isNotEmpty) _candleCache[key] = (_now, candles);
    return candles;
  }

  Future<List<Candle>> _geckoOhlc(String id, String cur, int days) async {
    final key = '$id/$cur/ohlc/$days';
    final hit = _cached(key);
    if (hit != null) return hit;
    final body = await _getJsonCached(
      '$_gecko/coins/$id/ohlc?vs_currency=$cur&days=$days',
      'ohlc_${id}_${cur}_$days',
    );
    if (body == null) return [];
    final chart = await _marketChart(id, cur, days);
    try {
      final candles = parseGeckoOhlc(
        jsonDecode(body) as List,
        _pairs(chart?['total_volumes']),
      );
      if (candles.isNotEmpty) _candleCache[key] = (_now, candles);
      return candles;
    } catch (_) {
      return [];
    }
  }

  // ----------------------------------------------------------------- prices

  Future<Map<String, double>>? _priceInFlight;

  /// Current price of [geckoId] in usd/btc/eth, cached for 30 s. Empty map
  /// when the request fails.
  Future<Map<String, double>> currentPrices(String geckoId) async {
    final hit = _priceCache[geckoId];
    if (hit != null && _now - hit.$1 < _priceCacheMs) return hit.$2;
    while (_priceInFlight != null) {
      await _priceInFlight;
      final again = _priceCache[geckoId];
      if (again != null && _now - again.$1 < _priceCacheMs) return again.$2;
    }
    final future = _fetchPrices(geckoId);
    _priceInFlight = future;
    try {
      return await future;
    } finally {
      _priceInFlight = null;
    }
  }

  Future<Map<String, double>> _fetchPrices(String geckoId) async {
    final prices = await simplePrices([geckoId], 'usd,btc,eth');
    final result = prices[geckoId] ?? const <String, double>{};
    _priceCache[geckoId] = (_now, result);
    return result;
  }

  /// `/simple/price` for several coins: id -> currency -> price.
  Future<Map<String, Map<String, double>>> simplePrices(
    List<String> ids,
    String currencies,
  ) async {
    final body = await getJson(
      '$_gecko/simple/price?ids=${ids.join(',')}&vs_currencies=$currencies',
      retry429: false,
    );
    if (body == null) return {};
    try {
      final obj = jsonDecode(body) as Map<String, dynamic>;
      return {
        for (final e in obj.entries)
          e.key: {
            for (final p in (e.value as Map<String, dynamic>).entries)
              if (p.value is num) p.key: (p.value as num).toDouble(),
          },
      };
    } catch (_) {
      return {};
    }
  }
}
