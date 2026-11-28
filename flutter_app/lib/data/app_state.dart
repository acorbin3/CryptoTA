import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../chart/viewport.dart';
import 'package:ta_core/backtester.dart';
import 'package:ta_core/candle.dart';
import 'package:ta_core/indicators.dart';
import 'package:ta_core/overlay_defs.dart';
import 'alerts.dart';
import 'analytics.dart';
import 'api.dart';
import 'candles.dart';
import 'live_price.dart';
import 'models.dart';

class OverlaySetting {
  bool selected;
  List<double> params;
  Map<int, int> colors;
  OverlaySetting(this.selected, this.params, this.colors);
}

/// One drawable series.
class PlotLine {
  final String label;
  final Color color;
  final LineType type;
  final List<double?> values;
  final int shift;
  const PlotLine(this.label, this.color, this.type, this.values, this.shift);
}

/// One indicator chart shown under the price chart.
class PanelModel {
  final OverlayKind kind;
  final String title;
  final List<PlotLine> lines;
  const PanelModel(this.kind, this.title, this.lines);
}

/// Everything the charts draw, rebuilt whenever candles or overlays change.
class ChartModel {
  final List<Candle> candles;
  final List<PlotLine> mainLines;
  final List<PanelModel> panels;
  final int rightPad;
  const ChartModel(this.candles, this.mainLines, this.panels, this.rightPad);
  int get slots => candles.length + rightPad;
}

class AppState extends ChangeNotifier {
  AppState._();
  static final AppState instance = AppState._();

  static const marketsFreshMs = 2 * 60 * 1000;
  static const maxFailedLoadRetries = 3;
  static const currencies = ['USD', 'BTC', 'ETH'];

  late SharedPreferences _prefs;
  final Api _api = Api.instance;
  final LivePriceFeed _feed = LivePriceFeed();
  final ChartViewport viewport = ChartViewport();

  // ---- coins / markets ----
  List<Coin> coins = [];
  Map<String, Coin> coinBySymbol = {};
  List<MarketCoin>? markets;
  String? marketStatus;
  Set<String> favorites = {};

  /// Price alerts still waiting to fire. See [refreshAlerts].
  List<PriceAlert> alerts = [];

  // ---- selection ----
  String coinSymbol = 'eth';
  String currency = 'USD';
  ChartInterval interval = ChartInterval.m1;
  final Map<OverlayKind, OverlaySetting> overlays = {};

  // ---- chart ----
  List<Candle> candles = [];
  String source = '';
  bool loading = false;

  /// True while earlier candles are being fetched for the left of the chart.
  bool loadingOlder = false;
  bool _noOlderHistory = false;
  int _olderRetryAt = 0;

  /// Most candles kept in memory; scrolling back stops loading here.
  static const maxCandles = 2000;
  String? failedText;
  double? livePrice;
  double priceDiff = 0;
  ChartModel model = const ChartModel([], [], [], 2);
  List<(int, int?)>? tradeMarkers;

  /// Percent charged on every simulated buy and sell in a backtest.
  /// Exchanges charge roughly 0.1% to 0.6%; 0.1% is the low end.
  static const double defaultBacktestFee = 0.1;
  static const List<double> backtestFeeChoices = [0, 0.05, 0.1, 0.25, 0.5, 1];
  double backtestFee = defaultBacktestFee;

  int _loadGeneration = 0;
  String? _failedKey;
  int _failedRetries = 0;
  Timer? _retryTimer;
  Timer? _refreshTimer;
  Timer? _pollTimer;
  Timer? _alertTimer;
  Timer? _recomputeTimer;
  bool _disposedTimers = true;

  String get pairLabel => '${coinSymbol.toUpperCase()}/$currency';
  Coin? get coin => coinBySymbol[coinSymbol];
  bool get weeklyPivots => interval.index >= 6;

  // ------------------------------------------------------------------ init

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    coinSymbol = _prefs.getString('coin') ?? 'eth';
    currency = _prefs.getString('currency') ?? 'USD';
    final savedInterval = _prefs.getInt('interval') ?? 0;
    interval = ChartInterval
        .values[savedInterval.clamp(0, ChartInterval.values.length - 1)];
    favorites = (_prefs.getStringList('favorite_coins') ?? const []).toSet();
    for (final def in overlayDefs) {
      overlays[def.kind] = _loadOverlay(def);
    }
    final savedFee = _prefs.getDouble('backtest_fee');
    if (savedFee != null && backtestFeeChoices.contains(savedFee)) {
      backtestFee = savedFee;
    }

    coins = await _api.loadCatalogFast();
    _indexCoins();
    if (coin == null && coins.isNotEmpty) {
      coinSymbol = coinBySymbol.containsKey('eth') ? 'eth' : coins.first.symbol;
    }
    _feed.onPrice = _onLivePrice;
    viewport.addListener(_loadOlderIfNearStart);
    resume();
    unawaited(loadChart(reset: true));
    unawaited(loadMarkets());
    unawaited(refreshAlerts());
  }

  void _indexCoins() {
    coinBySymbol = {for (final c in coins.reversed) c.symbol: c};
  }

  OverlaySetting _loadOverlay(OverlayDef def) {
    final defaults = [for (final p in def.params) p.value];
    try {
      final raw = _prefs.getString('overlay_${def.kind.name}');
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        final saved = (j['p'] as List)
            .map((e) => (e as num).toDouble())
            .toList();
        final params = [
          for (var i = 0; i < def.params.length; i++)
            i < saved.length
                ? saved[i]
                      .clamp(def.params[i].min, def.params[i].max)
                      .toDouble()
                : defaults[i],
        ];
        final colors = <int, int>{
          for (final e in (j['c'] as Map<String, dynamic>).entries)
            int.parse(e.key): e.value as int,
        };
        return OverlaySetting(j['s'] == true, params, colors);
      }
    } catch (_) {}
    return OverlaySetting(false, defaults, {});
  }

  void _saveOverlay(OverlayKind kind) {
    final s = overlays[kind]!;
    _prefs.setString(
      'overlay_${kind.name}',
      jsonEncode({
        's': s.selected,
        'p': s.params,
        'c': {for (final e in s.colors.entries) '${e.key}': e.value},
      }),
    );
  }

  /// Starts timers and the live feed (app in foreground).
  void resume() {
    if (!_disposedTimers) return;
    _disposedTimers = false;
    _refreshTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      // Also after the quick retries have given up: the connection may be
      // back, and nobody should have to find the Retry button to notice.
      if (!loading && (failedText == null || chartNeedsRetry)) loadChart();
      if (marketsNeedRetry) unawaited(loadMarkets());
    });
    _pollTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _pollPrice(),
    );
    _subscribeFeed();
    // The system runs background checks only now and then, and not at all
    // while the app is open: check alerts here too.
    _alertTimer = Timer.periodic(
      const Duration(seconds: 60),
      (_) => checkAlertsNow(),
    );
    unawaited(checkAlertsNow());
  }

  /// Fires any alert whose price has been crossed, then re-reads the list.
  Future<void> checkAlertsNow() async {
    if (alerts.isEmpty) return;
    try {
      await checkPriceAlerts();
    } catch (e) {
      debugPrint('Alert check failed: $e');
    }
    await refreshAlerts();
  }

  /// Stops timers and the live feed (app in background).
  void pause() {
    _disposedTimers = true;
    _refreshTimer?.cancel();
    _pollTimer?.cancel();
    _alertTimer?.cancel();
    _feed.stop();
  }

  // --------------------------------------------------------------- markets

  /// Shows cached market data at once, then refreshes it unless the cache
  /// is under two minutes old.
  Future<void> loadMarkets({bool force = false}) async {
    // one retry loop at a time: every return to the app used to start another
    if (_loadingMarkets) return;
    _loadingMarkets = true;
    try {
      await _loadMarkets(force);
    } finally {
      _loadingMarkets = false;
    }
  }

  bool _loadingMarkets = false;

  Future<void> _loadMarkets(bool force) async {
    if (markets == null) {
      final cached = await _api.loadMarketsFromCache();
      if (cached != null) {
        _applyMarkets(cached);
      } else {
        marketStatus = 'Loading market data…';
        notifyListeners();
      }
    }
    if (!force &&
        markets != null &&
        await _api.marketsCacheAgeMs() < marketsFreshMs) {
      return;
    }
    for (var attempt = 1; attempt <= 10; attempt++) {
      final fresh = await _api.fetchMarkets();
      if (fresh != null) {
        _applyMarkets(fresh);
        return;
      }
      if (markets != null) return; // keep showing the cached list
      marketStatus = _api.lastStatus == 429
          ? 'The data provider is busy. Retrying in a moment…'
          : 'Could not load market data. Retrying in a moment…';
      notifyListeners();
      await Future<void>.delayed(Duration(seconds: 5 * attempt));
    }
    marketStatus = 'Could not load market data.';
    notifyListeners();
  }

  void _applyMarkets(List<MarketCoin> list) {
    markets = list;
    marketStatus = null;
    final known = coinBySymbol.keys.toSet();
    final merged = <Coin>[
      for (final m in list) Coin(m.id, m.symbol.toLowerCase(), m.name, m.rank),
    ];
    final fromMarkets = {for (final c in merged) c.symbol};
    merged.addAll(coins.where((c) => !fromMarkets.contains(c.symbol)));
    coins = merged;
    _indexCoins();
    if (!known.containsAll(coinBySymbol.keys) && candles.isEmpty && !loading) {
      unawaited(loadChart(reset: true));
    }
    notifyListeners();
  }

  /// Favourites first (in market-cap order), everything else after.
  List<MarketCoin> get sortedMarkets {
    final list = markets ?? const <MarketCoin>[];
    return [
      ...list.where((m) => favorites.contains(m.symbol)),
      ...list.where((m) => !favorites.contains(m.symbol)),
    ];
  }

  void toggleFavorite(String symbol) {
    final added = !favorites.remove(symbol);
    if (added) favorites.add(symbol);
    Analytics.log('toggle_favorite', {'coin': symbol, 'on': added ? 1 : 0});
    _prefs.setStringList('favorite_coins', favorites.toList());
    notifyListeners();
  }

  /// Saves [alert] and asks for notification permission if it has not been
  /// asked yet. Returns false when notifications are not allowed, so the
  /// alert is saved but cannot notify until they are turned on.
  Future<bool> addAlert(PriceAlert alert) async {
    await PriceAlertStore.add(alert);
    final allowed = await requestNotificationPermission();
    Analytics.log('set_price_alert', {
      'coin': alert.symbol,
      'direction': alert.above ? 'above' : 'below',
      'notifications_allowed': allowed ? 1 : 0,
    });
    await refreshAlerts();
    return allowed;
  }

  Future<void> removeAlert(PriceAlert alert) async {
    await PriceAlertStore.remove(alert);
    Analytics.log('remove_price_alert', {'coin': alert.symbol});
    await refreshAlerts();
  }

  /// Reads the saved alerts again. A background check removes an alert once
  /// it has fired, so the list can shrink while the app is not looking.
  Future<void> refreshAlerts() async {
    try {
      alerts = await PriceAlertStore.load();
      notifyListeners();
    } catch (e) {
      debugPrint('Could not read price alerts: $e');
    }
  }

  // ------------------------------------------------------------- selection

  void selectPair(String symbol, String newCurrency) {
    final s = symbol.toLowerCase();
    if (s == coinSymbol && newCurrency == currency) return;
    coinSymbol = s;
    currency = newCurrency;
    _prefs.setString('coin', coinSymbol);
    _prefs.setString('currency', currency);
    Analytics.log('select_coin', {'coin': coinSymbol, 'currency': currency});
    _afterSelectionChange();
  }

  void selectInterval(ChartInterval value) {
    if (value == interval) return;
    interval = value;
    _prefs.setInt('interval', interval.index);
    Analytics.log('select_interval', {'interval': interval.label});
    // The price of the coin is the same on every time period: keep it.
    _afterSelectionChange(keepPrice: true);
  }

  void _afterSelectionChange({bool keepPrice = false}) {
    candles = [];
    if (!keepPrice) {
      livePrice = null;
      priceDiff = 0;
    }
    tradeMarkers = null;
    _failedKey = null;
    _failedRetries = 0;
    _noOlderHistory = false;
    _olderRetryAt = 0;
    loadingOlder = false;
    _rebuildModel();
    _subscribeFeed();
    notifyListeners();
    unawaited(loadChart(reset: true));
  }

  void _subscribeFeed() {
    if (_disposedTimers) return;
    if (currencies.contains(currency)) {
      _feed.subscribe('${coinSymbol.toUpperCase()}-$currency');
    } else {
      _feed.stop();
    }
  }

  // ----------------------------------------------------------------- chart

  Future<void> loadChart({bool reset = false, bool manual = false}) async {
    final c = coin;
    if (c == null) {
      failedText = 'No coin list yet.';
      notifyListeners();
      return;
    }
    final generation = ++_loadGeneration;
    final key = '$coinSymbol/$currency/${interval.name}';
    if (manual) {
      _failedKey = null;
      _failedRetries = 0;
    }
    _retryTimer?.cancel();
    if (candles.isEmpty || manual) {
      loading = true;
      notifyListeners();
    }
    final result = await _api.fetchCandles(c, currency, interval);
    if (generation != _loadGeneration) return;
    loading = false;

    if (result.candles.isEmpty) {
      if (candles.isNotEmpty) {
        notifyListeners(); // keep what is on screen
        return;
      }
      if (_failedKey != key) {
        _failedKey = key;
        _failedRetries = 0;
      }
      if (_failedRetries < maxFailedLoadRetries) {
        _failedRetries++;
        final busy = _api.lastStatus == 429;
        failedText = busy
            ? 'The data provider is busy.\nRetrying in a moment…'
            : 'Could not load $pairLabel.\nRetrying in a moment…';
        // a quick first retry covers one-off network blips; later ones
        // wait out a rate limit
        const delays = [3, 20, 45];
        _retryTimer = Timer(Duration(seconds: delays[_failedRetries - 1]), () {
          if (_failedKey == key) loadChart();
        });
      } else {
        failedText = 'Could not load $pairLabel.';
        Analytics.log('chart_load_failed', {
          'pair': pairLabel,
          'interval': interval.label,
          'status': _api.lastStatus,
        });
      }
      source = 'No data';
      notifyListeners();
      return;
    }

    _failedKey = null;
    _failedRetries = 0;
    failedText = null;
    final hadCandles = candles.isNotEmpty;
    // a refresh brings only the newest candles: keep earlier history
    candles = mergeRefreshedCandles(candles, result.candles);
    source = result.source;
    // New candles must not undo a newer live price. The last candle of a
    // long time period can be minutes old, so after a change of period the
    // price already on screen stays, and the candles are brought up to it.
    final live = livePrice;
    if (live != null && (_feed.streaming || !hadCandles)) {
      _applyPriceToCandles(live);
      if (!_feed.streaming) unawaited(_pollPrice());
    } else {
      final last = candles.last.close;
      final previous = candles.length > 1
          ? candles[candles.length - 2].close
          : last;
      livePrice = last;
      priceDiff = last - previous;
    }
    _rebuildModel();
    if (reset || !hadCandles) {
      viewport.reset(model.slots, candles: model.candles.length);
    } else {
      viewport.setTotal(model.slots, candles: model.candles.length);
    }
    notifyListeners();
  }

  void _loadOlderIfNearStart() {
    if (viewport.total > 0 && viewport.start < 30) unawaited(loadOlder());
  }

  /// Fetches the candles before the oldest one on the chart and puts them
  /// in front, leaving the view where it is. Coinbase pairs only: the
  /// CoinGecko fallback has no deeper history to page through.
  Future<void> loadOlder() async {
    final c = coin;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (c == null ||
        _disposedTimers ||
        loading ||
        loadingOlder ||
        _noOlderHistory ||
        source != 'Coinbase' ||
        now < _olderRetryAt ||
        candles.length >= maxCandles) {
      return;
    }
    final rolledUp = interval.seconds > interval.cbGranularity;
    final keepFrom = rolledUp ? 1 : 0;
    if (candles.length <= keepFrom) return;
    final before = candles[keepFrom].time;
    final key = '$coinSymbol/$currency/${interval.name}';
    loadingOlder = true;
    notifyListeners();
    final older = await _api.fetchOlderCandles(c, currency, interval, before);
    if (key != '$coinSymbol/$currency/${interval.name}') return;
    loadingOlder = false;
    if (older == null) {
      _olderRetryAt = DateTime.now().millisecondsSinceEpoch + 15000;
    } else if (candles.length > keepFrom && candles[keepFrom].time == before) {
      final merged = prependOlderCandles(candles, older, dropFirst: rolledUp);
      final added = merged.length - candles.length;
      if (added <= 0) {
        _noOlderHistory = true;
      } else {
        candles = merged;
        final markers = tradeMarkers;
        if (markers != null) {
          tradeMarkers = [
            for (final (buy, sell) in markers)
              (buy + added, sell == null ? null : sell + added),
          ];
        }
        _rebuildModel();
        viewport.shiftBy(added, model.slots);
      }
    }
    notifyListeners();
  }

  void _onLivePrice(String product, double price) {
    if (product != '${coinSymbol.toUpperCase()}-$currency') return;
    _setPrice(price);
  }

  Future<void> _pollPrice() async {
    if (_feed.streaming || candles.isEmpty) return;
    final c = coin;
    if (c == null) return;
    final symbol = coinSymbol, cur = currency;
    final prices = await _api.currentPrices(c.id);
    if (symbol != coinSymbol || cur != currency) return;
    final price = prices[cur.toLowerCase()];
    if (price != null && price > 0) _setPrice(price);
  }

  void _setPrice(double price) {
    final old = livePrice;
    if (old != null && old != price) priceDiff = price - old;
    livePrice = price;
    if (candles.isNotEmpty) {
      _applyPriceToCandles(price);
      _recomputeTimer ??= Timer(const Duration(milliseconds: 800), () {
        _recomputeTimer = null;
        _rebuildModel();
        viewport.setTotal(model.slots, candles: model.candles.length);
        notifyListeners();
      });
    }
    notifyListeners();
  }

  /// Folds a live price into the newest candle, opening new candles when
  /// the current one has ended.
  void _applyPriceToCandles(double price) {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final list = List<Candle>.of(candles);
    var last = list.last;
    var added = 0;
    while (now >= last.endTime && added < 500) {
      last = Candle(
        time: last.endTime,
        period: last.period,
        open: last.close,
        high: last.close,
        low: last.close,
        close: last.close,
        volume: 0,
      );
      list.add(last);
      added++;
    }
    list[list.length - 1] = last.copyWith(
      close: price,
      high: price > last.high ? price : last.high,
      low: price < last.low ? price : last.low,
    );
    candles = list;
  }

  /// True once automatic retries have stopped and the chart needs the user
  /// to ask again.
  bool get chartNeedsRetry {
    final text = failedText;
    return text != null && !text.contains('Retrying') && !loading;
  }

  /// The same for the market list.
  bool get marketsNeedRetry {
    final text = marketStatus;
    return text != null &&
        text.startsWith('Could not') &&
        !text.contains('Retrying');
  }

  /// Market data for [symbol] (any case), once the market list has loaded.
  MarketCoin? marketFor(String symbol) {
    final s = symbol.toLowerCase();
    for (final m in markets ?? const <MarketCoin>[]) {
      if (m.symbol.toLowerCase() == s) return m;
    }
    return null;
  }

  /// How far the price is from the previous candle's close, in percent:
  /// the move over the current time period.
  double? get periodChangePercent {
    final price = livePrice;
    if (price == null || candles.length < 2) return null;
    final previous = candles[candles.length - 2].close;
    if (previous <= 0) return null;
    return (price - previous) / previous * 100;
  }

  /// USD value of one unit of the selected coin, for non-USD pairs.
  double? get usdPrice {
    if (currency == 'USD') return null;
    for (final m in markets ?? const <MarketCoin>[]) {
      if (m.symbol.toLowerCase() == coinSymbol) return m.price;
    }
    return null;
  }

  // -------------------------------------------------------------- overlays

  Color lineColor(OverlayKind kind, int line) {
    final saved = overlays[kind]?.colors[line];
    return saved != null
        ? Color(saved)
        : overlayDefByKind[kind]!.lines[line].color;
  }

  void toggleOverlay(OverlayKind kind, bool selected) {
    overlays[kind]!.selected = selected;
    Analytics.log('toggle_overlay', {
      'overlay': kind.name,
      'on': selected ? 1 : 0,
    });
    _saveOverlay(kind);
    _rebuildModel();
    viewport.setTotal(model.slots, candles: model.candles.length);
    notifyListeners();
  }

  void setParam(OverlayKind kind, int index, double value) {
    final def = overlayDefByKind[kind]!.params[index];
    var v = value.clamp(def.min, def.max).toDouble();
    if (def.isInt) v = v.roundToDouble();
    overlays[kind]!.params[index] = v;
    _saveOverlay(kind);
    if (overlays[kind]!.selected) {
      _rebuildModel();
      viewport.setTotal(model.slots, candles: model.candles.length);
    }
    notifyListeners();
  }

  void setLineColor(OverlayKind kind, int line, Color? color) {
    if (color == null) {
      overlays[kind]!.colors.remove(line);
    } else {
      overlays[kind]!.colors[line] = color.toARGB32();
    }
    _saveOverlay(kind);
    _rebuildModel();
    notifyListeners();
  }

  void _rebuildModel() {
    final mainLines = <PlotLine>[];
    final panels = <PanelModel>[];
    var rightPad = 2;
    for (final def in overlayDefs) {
      final setting = overlays[def.kind];
      if (setting == null || !setting.selected) continue;
      List<TaLine> lines;
      try {
        lines = computeOverlay(
          def.kind,
          candles,
          setting.params,
          weeklyPivots: weeklyPivots,
        );
      } catch (e, st) {
        debugPrint('Indicator ${def.kind} failed: $e');
        Analytics.error(e, st, reason: 'indicator ${def.kind.name}');
        continue;
      }
      final plots = <PlotLine>[
        for (var i = 0; i < lines.length && i < def.lines.length; i++)
          PlotLine(
            def.lines[i].legend,
            lineColor(def.kind, i),
            def.lines[i].type,
            lines[i].values,
            lines[i].shift,
          ),
      ];
      for (final l in lines) {
        if (l.shift + 1 > rightPad) rightPad = l.shift + 1;
      }
      if (def.separateChart) {
        panels.add(PanelModel(def.kind, def.title, plots));
      } else {
        mainLines.addAll(plots);
      }
    }
    model = ChartModel(candles, mainLines, panels, rightPad);
  }

  // -------------------------------------------------------------- backtest

  List<BacktestResult> runBacktests() {
    final results = runAllBacktests(candles, feePercent: backtestFee);
    Analytics.log('run_backtest', {
      'pair': pairLabel,
      'interval': interval.label,
      'results': results.length,
      'fee': backtestFee,
    });
    return results;
  }

  void setBacktestFee(double percent) {
    backtestFee = percent;
    _prefs.setDouble('backtest_fee', percent);
    notifyListeners();
  }

  void showTrades(List<(int, int?)>? trades) {
    tradeMarkers = trades;
    notifyListeners();
  }
}
