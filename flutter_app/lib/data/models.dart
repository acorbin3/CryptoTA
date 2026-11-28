/// Chart time periods. [cbGranularity] is the Coinbase candle size fetched
/// and rolled up into [seconds]-wide candles.
enum ChartInterval {
  // minutes and hours in lower case: "1M" reads as one month
  m1('1m', 60, 60),
  m3('3m', 180, 60),
  m5('5m', 300, 300),
  m15('15m', 900, 900),
  m30('30m', 1800, 900),
  h1('1h', 3600, 3600),
  h2('2h', 7200, 3600),
  h4('4h', 14400, 3600),
  h6('6h', 21600, 21600),
  h12('12h', 43200, 21600),
  d1('1D', 86400, 86400),
  d3('3D', 259200, 86400),
  w1('1W', 604800, 86400);

  final String label;
  final int seconds;
  final int cbGranularity;
  const ChartInterval(this.label, this.seconds, this.cbGranularity);
}

class Coin {
  final String id; // CoinGecko id, e.g. "ethereum"
  final String symbol; // lower case, e.g. "eth"
  final String name;
  final int rank;
  const Coin(this.id, this.symbol, this.name, this.rank);
}

class MarketCoin {
  final String id;
  final String symbol; // upper case
  final String name;
  final String? image;
  final int rank;
  final double price;
  final double marketCap;
  final double volume24h;
  final double supply;
  final double change24h;
  final double change7d;
  final List<double> sparkline7d;

  const MarketCoin({
    required this.id,
    required this.symbol,
    required this.name,
    required this.image,
    required this.rank,
    required this.price,
    required this.marketCap,
    required this.volume24h,
    required this.supply,
    required this.change24h,
    required this.change7d,
    required this.sparkline7d,
  });

  List<double> get sparkline24h => sparkline7d.length <= 24
      ? sparkline7d
      : sparkline7d.sublist(sparkline7d.length - 24);
}

/// The sign in front of a price of [symbol]: an index such as ^GSPC is
/// counted in points, not dollars.
String priceSign(String symbol) => symbol.startsWith('^') ? '' : '\$';

class PriceAlert {
  final String symbol;
  final String geckoId;
  final bool above;
  final double threshold;
  const PriceAlert(this.symbol, this.geckoId, this.above, this.threshold);

  Map<String, dynamic> toJson() => {
    'symbol': symbol,
    'geckoId': geckoId,
    'above': above,
    'threshold': threshold,
  };

  static PriceAlert fromJson(Map<String, dynamic> j) => PriceAlert(
    j['symbol'] as String,
    j['geckoId'] as String,
    j['above'] as bool,
    (j['threshold'] as num).toDouble(),
  );
}
