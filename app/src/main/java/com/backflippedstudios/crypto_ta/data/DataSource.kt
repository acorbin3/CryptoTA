package com.backflippedstudios.crypto_ta.data

import com.backflippedstudios.crypto_ta.data.retrofit.CryptoList
import com.backflippedstudios.crypto_ta.data.retrofit.Datum
import com.backflippedstudios.crypto_ta.data.retrofit.Quote
import com.backflippedstudios.crypto_ta.data.retrofit.USD
import com.github.mikephil.charting.data.Entry
import com.google.gson.Gson
import com.google.gson.JsonObject
import com.google.gson.JsonParser
import com.google.gson.annotations.SerializedName
import org.ta4j.core.BaseTick
import org.ta4j.core.Decimal
import org.ta4j.core.Tick
import org.threeten.bp.Instant
import org.threeten.bp.ZoneId
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.locks.Lock
import java.util.concurrent.locks.ReentrantLock
import kotlin.collections.ArrayList
import kotlin.collections.HashMap

/**
 * Created by C0rbin on 11/15/2017.
 * Rewritten 2026 to use the CoinGecko API (cryptowat.ch was shut down in 2023).
 */
class DataSource {

    // geckoDays: CoinGecko free-tier OHLC granularity is driven by the "days"
    // window (1 day -> 30 min candles, 2-30 days -> 4 h, 31+ -> 4 day candles).
    // cbGranularity: nearest supported Coinbase Exchange candle size in seconds
    // (60, 300, 900, 3600, 21600, 86400).
    enum class Interval(val seconds: Long, val geckoDays: Int, val cbGranularity: Int) {
        _1MIN(60, 1, 60),
        _3MIN(60 * 3, 1, 300),
        _5MIN(60 * 5, 1, 300),
        _15MIN(60 * 15, 1, 900),
        _30MIN(60 * 30, 1, 900),
        _1HOUR(60 * 60, 7, 3600),
        _2HOUR(60 * 60 * 2, 14, 3600),
        _4HOUR(60 * 60 * 4, 30, 3600),
        _6HOUR(60 * 60 * 6, 30, 21600),
        _12HOUR(60 * 60 * 12, 30, 21600),
        _1DAY(60 * 60 * 24, 180, 86400),
        _3DAY(60 * 60 * 24 * 3, 365, 86400),
        _1WEEK(60 * 60 * 24 * 7, 365, 86400)
    }

    data class Exchange(
            @SerializedName("exchange") val exchange: String,
            @SerializedName("paring") val paring: String,
            @SerializedName("active") val active: Boolean,
            @SerializedName("url") val url: String
    )

    data class Asset(
            @SerializedName("id") val id: Int,
            @SerializedName("symboal") val symbol: String,
            @SerializedName("name") val name: String,
            @SerializedName("legal_tender") val FiatLegalTender: Boolean,
            @SerializedName("url") val url: String, // CoinGecko coin id, e.g. "ethereum"
            @SerializedName("exchanges") var exchanges: ArrayList<Exchange> = ArrayList()
    )

    object data {
        var coins: HashMap<String, Asset> = HashMap()
        var coinData: HashMap<String, ArrayList<Entry>> = HashMap()
        var lockCoinData: Lock = ReentrantLock()
        var marketCapList: CryptoList? = null
    }

    data class CoinData(
            val coinPair: String,
            var avgPercentChange: Double,
            val marketList: ArrayList<MarketData>
    )

    data class MarketData(
            val exchange: String,
            val coinPair: String,
            val lastPrice: Double,
            val percentChange: Double
    )

    // ---- CoinGecko response models ----

    private class GeckoSparkline {
        @SerializedName("price")
        var price: List<Double>? = null
    }

    private class GeckoMarket {
        @SerializedName("id")
        var id: String? = null
        @SerializedName("symbol")
        var symbol: String? = null
        @SerializedName("name")
        var name: String? = null
        @SerializedName("image")
        var image: String? = null
        @SerializedName("current_price")
        var currentPrice: Double? = null
        @SerializedName("market_cap")
        var marketCap: Double? = null
        @SerializedName("market_cap_rank")
        var marketCapRank: Int? = null
        @SerializedName("total_volume")
        var totalVolume: Double? = null
        @SerializedName("total_supply")
        var totalSupply: Double? = null
        @SerializedName("circulating_supply")
        var circulatingSupply: Double? = null
        @SerializedName("price_change_percentage_24h_in_currency")
        var percentChange24h: Double? = null
        @SerializedName("price_change_percentage_7d_in_currency")
        var percentChange7d: Double? = null
        @SerializedName("sparkline_in_7d")
        var sparkline: GeckoSparkline? = null
    }

    companion object {
        private const val API_ROOT = "https://api.coingecko.com/api/v3"
        private val gson = Gson()

        // Which provider produced the candles currently on screen
        @Volatile
        var lastCandleSource: String = "CoinGecko"

        // Set once by MainActivity; used for the on-disk response cache so the
        // app can open instantly with stale data while fresh data loads.
        @Volatile
        var appContext: android.content.Context? = null

        // Simple caches so spinner changes and the live-price timer don't hammer
        // CoinGecko's free-tier rate limit (~10-30 calls/min).
        private val tickCache = HashMap<String, Pair<Long, ArrayList<Tick>>>()
        private val priceCache = HashMap<String, Pair<Long, HashMap<String, Float>>>()
        private val cbMissingProducts = java.util.Collections.synchronizedSet(HashSet<String>())
        private const val TICK_CACHE_MS = 60_000L
        private const val PRICE_CACHE_MS = 30_000L
    }

    @Volatile
    private var lastHttpCode = 0

    private fun httpGetJson(urlStr: String): String? {
        for (attempt in 0..1) {
            try {
                val connection = URL(urlStr).openConnection() as HttpURLConnection
                connection.requestMethod = "GET"
                connection.connectTimeout = 15_000
                connection.readTimeout = 15_000
                connection.setRequestProperty("Accept", "application/json")
                connection.setRequestProperty("User-Agent", "CryptoTA-Android")
                val code = connection.responseCode
                lastHttpCode = code
                if (code == 200) {
                    val body = InputStreamReader(connection.inputStream, "UTF-8").use { it.readText() }
                    connection.disconnect()
                    return body
                }
                println("CoinGecko request failed ($code): $urlStr")
                connection.disconnect()
                // Rate limited: back off once, then give up so the UI isn't stalled
                if (code == 429 && attempt == 0) {
                    Thread.sleep(4_000)
                    continue
                }
                return null
            } catch (e: Exception) {
                println("CoinGecko request error for $urlStr: ${e.message}")
                return null
            }
        }
        return null
    }

    private fun cacheFile(key: String): java.io.File? =
            appContext?.let { java.io.File(it.cacheDir, "api_$key.json") }

    private fun writeCache(key: String, body: String) {
        try {
            cacheFile(key)?.writeText(body)
        } catch (e: Exception) {
        }
    }

    private fun readCache(key: String): String? {
        return try {
            cacheFile(key)?.takeIf { it.exists() }?.readText()
        } catch (e: Exception) {
            null
        }
    }

    // Network first; successful bodies are cached to disk and replayed when the
    // network (or the rate limit) fails.
    private fun httpGetJsonCached(urlStr: String, cacheKey: String): String? {
        val body = httpGetJson(urlStr)
        if (body != null) {
            writeCache(cacheKey, body)
            return body
        }
        val cached = readCache(cacheKey)
        if (cached != null) println("Using cached response for $cacheKey")
        return cached
    }

    private fun geckoIdFor(coin: String): String? = data.coins[coin.toLowerCase()]?.url

    /**
     * Loads the top coins from CoinGecko, populating the coin catalog, the
     * market-cap tab data, and the 24h/7d sparkline mini-charts in one request.
     */
    fun initCoinsGecko(): Boolean {
        val body = httpGetJson("$API_ROOT/coins/markets?vs_currency=usd&order=market_cap_desc" +
                "&per_page=250&page=1&sparkline=true&price_change_percentage=24h,7d") ?: return false
        val ok = parseMarkets(body)
        if (ok) {
            writeCache("markets", body)
            lastCatalogJson?.let { writeCache("catalog", it) }
        }
        return ok
    }

    // ---- Coin catalog (symbol / name / CoinGecko id), kept separate from the
    // 1 MB market response so the chart tab never waits on it ----

    private var lastCatalogJson: String? = null

    /**
     * Fills the coin catalog without touching the network: from the slim
     * on-disk catalog if there is one, else from the snapshot bundled in the
     * APK (assets/coins_seed.json). Takes a few milliseconds.
     */
    fun loadCatalogFast(): Boolean {
        if (data.coins.isNotEmpty()) return true
        val body = readCache("catalog") ?: readAsset("coins_seed.json") ?: return false
        return applyCatalog(body)
    }

    internal fun applyCatalog(body: String): Boolean {
        val entries: Array<GeckoMarket> = try {
            gson.fromJson(body, Array<GeckoMarket>::class.java)
        } catch (e: Exception) {
            println("Failed to parse coin catalog: ${e.message}")
            return false
        }
        data.lockCoinData.lock()
        try {
            for (entry in entries) {
                val geckoId = entry.id ?: continue
                val symbol = entry.symbol?.toLowerCase() ?: continue
                // Live market data, if already loaded, wins over the catalog
                if (data.coins.containsKey(symbol)) continue
                data.coins[symbol] = catalogAsset(symbol, entry.name ?: symbol, geckoId, entry.marketCapRank ?: 0)
            }
        } finally {
            data.lockCoinData.unlock()
        }
        println("Coin catalog ready: ${data.coins.size} coins")
        return data.coins.isNotEmpty()
    }

    private fun catalogAsset(symbol: String, name: String, geckoId: String, rank: Int): Asset =
            Asset(rank, symbol, name, false, geckoId, arrayListOf(
                    Exchange("CoinGecko", symbol + "usd", true, geckoId),
                    Exchange("CoinGecko", symbol + "btc", true, geckoId),
                    Exchange("CoinGecko", symbol + "eth", true, geckoId)))

    private fun readAsset(name: String): String? {
        return try {
            appContext?.assets?.open(name)?.bufferedReader()?.use { it.readText() }
        } catch (e: Exception) {
            null
        }
    }

    /** Age of the cached market response, or Long.MAX_VALUE if there is none. */
    fun marketsCacheAgeMs(): Long {
        val file = cacheFile("markets")?.takeIf { it.exists() } ?: return Long.MAX_VALUE
        return System.currentTimeMillis() - file.lastModified()
    }

    // Instant cold open: replay the last successful market response from disk
    fun loadCoinsFromCache(): Boolean = readCache("markets")?.let { parseMarkets(it) } ?: false

    private fun parseMarkets(body: String): Boolean {
        val markets: Array<GeckoMarket> = try {
            gson.fromJson(body, Array<GeckoMarket>::class.java)
        } catch (e: Exception) {
            println("Failed to parse CoinGecko markets: ${e.message}")
            return false
        }

        val cryptoList = CryptoList()
        val datumList = ArrayList<Datum>()
        val catalog = ArrayList<Map<String, Any?>>()

        data.lockCoinData.lock()
        try {
            for (market in markets) {
                val geckoId = market.id ?: continue
                val symbol = market.symbol?.toLowerCase() ?: continue

                data.coins[symbol] = catalogAsset(symbol, market.name ?: symbol, geckoId, market.marketCapRank ?: 0)
                catalog.add(mapOf("id" to geckoId, "symbol" to symbol,
                        "name" to (market.name ?: symbol), "market_cap_rank" to market.marketCapRank))

                // Market-cap tab entry, mapped onto the existing model
                val datum = Datum()
                datum.id = market.marketCapRank
                datum.name = market.name
                datum.symbol = market.symbol?.toUpperCase()
                datum.slug = geckoId
                datum.imageUrl = market.image
                datum.totalSupply = market.totalSupply ?: market.circulatingSupply
                val usd = USD()
                usd.price = market.currentPrice
                usd.volume24h = market.totalVolume
                usd.marketCap = market.marketCap
                usd.percentChange24h = market.percentChange24h
                usd.percentChange7d = market.percentChange7d
                val quote = Quote()
                quote.usd = usd
                datum.quote = quote
                datumList.add(datum)

                // Sparkline (7d of hourly prices) feeds the mini charts
                val prices = market.sparkline?.price
                if (prices != null && prices.isNotEmpty()) {
                    val entries7d = ArrayList<Entry>()
                    prices.forEachIndexed { i, p -> entries7d.add(Entry(i.toFloat(), p.toFloat())) }
                    data.coinData[symbol + "_7d"] = entries7d

                    val last24 = prices.takeLast(24)
                    val entries24 = ArrayList<Entry>()
                    last24.forEachIndexed { i, p -> entries24.add(Entry(i.toFloat(), p.toFloat())) }
                    data.coinData[symbol + "_24h"] = entries24
                }
            }
        } finally {
            data.lockCoinData.unlock()
        }

        if (datumList.isNotEmpty()) lastCatalogJson = gson.toJson(catalog)
        cryptoList.data = datumList
        data.marketCapList = cryptoList
        println("Loaded ${datumList.size} coins from CoinGecko")
        return datumList.isNotEmpty()
    }

    fun getData(coin: String, exchange: String, currency: String, interval: Interval): ArrayList<Tick> {
        // Coinbase Exchange first: real per-candle volume, exchange-grade
        // granularity, and a far friendlier rate limit than CoinGecko's free tier
        if (currency.toLowerCase() in listOf("usd", "btc", "eur")) {
            val product = coin.toUpperCase() + "-" + currency.toUpperCase()
            val cbTicks = aggregateTicks(getCoinbaseTicks(product, interval), interval.seconds)
            if (cbTicks.size >= 10) {
                lastCandleSource = "Coinbase"
                return cbTicks
            }
        }
        val geckoId = geckoIdFor(coin) ?: return ArrayList()
        val vs = currency.toLowerCase()
        // CoinGecko's OHLC endpoint only has 30 min / 4 h / 4 d candles. Use it
        // where that matches; build every other interval from the price series
        // (5 min points for 1 day, hourly up to 90 days, daily beyond).
        val ticks = when (interval) {
            Interval._1MIN, Interval._3MIN, Interval._5MIN -> getSeriesTicks(geckoId, vs, 1, 300)
            Interval._15MIN -> getSeriesTicks(geckoId, vs, 1, interval.seconds)
            Interval._30MIN -> getTicks(geckoId, vs, 1)
            Interval._1HOUR -> getSeriesTicks(geckoId, vs, 14, interval.seconds)
            Interval._2HOUR -> getSeriesTicks(geckoId, vs, 30, interval.seconds)
            Interval._4HOUR -> getTicks(geckoId, vs, 30)
            Interval._6HOUR, Interval._12HOUR, Interval._1DAY -> getSeriesTicks(geckoId, vs, 90, interval.seconds)
            Interval._3DAY, Interval._1WEEK -> getSeriesTicks(geckoId, vs, 365, interval.seconds)
        }
        if (ticks.isNotEmpty()) lastCandleSource = "CoinGecko"
        return ticks
    }

    // Candles built from CoinGecko's price series (one request, incl. volume)
    private fun getSeriesTicks(geckoId: String, vsCurrency: String, days: Int, targetSeconds: Long): ArrayList<Tick> {
        val cacheKey = "$geckoId/$vsCurrency/series/$days/$targetSeconds"
        synchronized(tickCache) {
            tickCache[cacheKey]?.let { (time, ticks) ->
                if (System.currentTimeMillis() - time < TICK_CACHE_MS) {
                    return ArrayList(ticks)
                }
            }
        }
        val body = httpGetJsonCached("$API_ROOT/coins/$geckoId/market_chart?vs_currency=$vsCurrency&days=$days",
                "vol_${geckoId}_${vsCurrency}_$days")
                ?: return ArrayList()
        val ticks = try {
            val obj: JsonObject = JsonParser.parseString(body).asJsonObject
            val prices = gson.fromJson(obj.get("prices"), Array<DoubleArray>::class.java).toList()
            val volumes = gson.fromJson(obj.get("total_volumes"), Array<DoubleArray>::class.java).toList()
            buildTicksFromSeries(prices, volumes, targetSeconds, ZoneId.systemDefault())
        } catch (e: Exception) {
            println("Failed to parse price series: ${e.message}")
            ArrayList<Tick>()
        }
        println("Built ${ticks.size} candles for $geckoId/$vsCurrency days=$days @${targetSeconds}s")
        if (ticks.isNotEmpty()) {
            synchronized(tickCache) {
                tickCache[cacheKey] = Pair(System.currentTimeMillis(), ArrayList(ticks))
            }
        }
        return ticks
    }

    /**
     * Turns [timeMs, price] points into [targetSeconds]-wide candles. Each
     * candle opens at the previous close; volume is the 24h rolling volume at
     * the end of the candle (CoinGecko has no per-candle volume).
     */
    internal fun buildTicksFromSeries(prices: List<DoubleArray>, volumes: List<DoubleArray>,
                                      targetSeconds: Long, zone: ZoneId): ArrayList<Tick> {
        val out = ArrayList<Tick>()
        val offset = if (targetSeconds == 7L * 24 * 60 * 60) 4L * 24 * 60 * 60 else 0L
        val period = org.threeten.bp.Duration.ofSeconds(targetSeconds)

        var bucket = Long.MIN_VALUE
        var open = 0.0
        var high = 0.0
        var low = 0.0
        var close = 0.0
        var haveClose = false
        var volumeIndex = 0
        fun flush() {
            if (bucket == Long.MIN_VALUE) return
            val endSeconds = bucket * targetSeconds + offset + targetSeconds
            while (volumeIndex + 1 < volumes.size && volumes[volumeIndex + 1][0] <= endSeconds * 1000.0) {
                volumeIndex++
            }
            val volume = volumes.getOrNull(volumeIndex)?.getOrNull(1) ?: 0.0
            out.add(BaseTick(period, Instant.ofEpochSecond(endSeconds).atZone(zone),
                    Decimal.valueOf(open), Decimal.valueOf(high), Decimal.valueOf(low),
                    Decimal.valueOf(close), Decimal.valueOf(volume)))
        }
        for (point in prices) {
            if (point.size < 2 || point[1] <= 0.0) continue
            val b = Math.floorDiv((point[0] / 1000.0).toLong() - offset, targetSeconds)
            if (b != bucket) {
                flush()
                bucket = b
                open = if (haveClose) close else point[1]
                high = open
                low = open
            }
            if (point[1] > high) high = point[1]
            if (point[1] < low) low = point[1]
            close = point[1]
            haveClose = true
        }
        flush()
        return out
    }

    /**
     * Rolls candles up into [targetSeconds]-wide candles. Coinbase only serves
     * 1m/5m/15m/1h/6h/1d, so 3M, 30M, 2H, 4H, 12H, 3D and 1W are built here.
     * Buckets are aligned to the epoch (weeks to Monday 00:00 UTC).
     */
    internal fun aggregateTicks(source: List<Tick>, targetSeconds: Long): ArrayList<Tick> {
        if (source.isEmpty()) return ArrayList()
        val sourceSeconds = source[0].timePeriod.seconds
        if (sourceSeconds <= 0 || targetSeconds <= sourceSeconds) return ArrayList(source)

        // 1970-01-05 was a Monday
        val offset = if (targetSeconds == 7L * 24 * 60 * 60) 4L * 24 * 60 * 60 else 0L
        val period = org.threeten.bp.Duration.ofSeconds(targetSeconds)
        val zone = source[0].endTime.zone
        val out = ArrayList<Tick>()

        var bucket = Long.MIN_VALUE
        var open = Decimal.ZERO
        var high = Decimal.ZERO
        var low = Decimal.ZERO
        var close = Decimal.ZERO
        var volume = Decimal.ZERO
        fun flush() {
            if (bucket == Long.MIN_VALUE) return
            val end = Instant.ofEpochSecond(bucket * targetSeconds + offset + targetSeconds).atZone(zone)
            out.add(BaseTick(period, end, open, high, low, close, volume))
        }
        for (tick in source) {
            val start = tick.beginTime.toEpochSecond()
            val b = Math.floorDiv(start - offset, targetSeconds)
            if (b != bucket) {
                flush()
                bucket = b
                open = tick.openPrice
                high = tick.maxPrice
                low = tick.minPrice
                volume = Decimal.ZERO
            }
            if (tick.maxPrice.isGreaterThan(high)) high = tick.maxPrice
            if (tick.minPrice.isLessThan(low)) low = tick.minPrice
            close = tick.closePrice
            volume = volume.plus(tick.volume)
        }
        flush()
        return out
    }

    private fun getCoinbaseTicks(product: String, interval: Interval): ArrayList<Tick> {
        val ticks = ArrayList<Tick>()
        if (product in cbMissingProducts) return ticks

        val cacheKey = "cb_${product}_${interval.cbGranularity}"
        synchronized(tickCache) {
            tickCache[cacheKey]?.let { (time, cached) ->
                if (System.currentTimeMillis() - time < TICK_CACHE_MS) {
                    return ArrayList(cached)
                }
            }
        }

        val body = httpGetJsonCached(
                "https://api.exchange.coinbase.com/products/$product/candles?granularity=${interval.cbGranularity}",
                cacheKey)
        if (body == null) {
            // Unknown product: remember so we don't ask Coinbase again this session
            if (lastHttpCode == 404) cbMissingProducts.add(product)
            return ticks
        }

        val candles: Array<DoubleArray> = try {
            gson.fromJson(body, Array<DoubleArray>::class.java)
        } catch (e: Exception) {
            println("Failed to parse Coinbase candles: ${e.message}")
            return ticks
        }
        // Coinbase returns [time, low, high, open, close, volume], newest first
        candles.reverse()
        var lastTick: Tick? = null
        for (candle in candles) {
            if (candle.size < 6) continue
            val period = org.threeten.bp.Duration.ofSeconds(interval.cbGranularity.toLong())
            val z = Instant.ofEpochSecond(candle[0].toLong()).plus(period).atZone(ZoneId.systemDefault())
            var open = candle[3]
            if (lastTick != null && !lastTick.closePrice.isEqual(Decimal.valueOf(open))) {
                open = lastTick.closePrice.toDouble()
            }
            val currentTick = BaseTick(period, z,
                    Decimal.valueOf(open),
                    Decimal.valueOf(candle[2]),
                    Decimal.valueOf(candle[1]),
                    Decimal.valueOf(candle[4]),
                    Decimal.valueOf(candle[5]))
            if (currentTick.closePrice.isEqual(Decimal.valueOf(0)) or currentTick.minPrice.isEqual(Decimal.valueOf(0))) {
                if (lastTick != null) ticks.add(lastTick)
            } else {
                ticks.add(currentTick)
                lastTick = currentTick
            }
        }
        println("Parsed ${ticks.size} Coinbase candles for $product@${interval.cbGranularity}s")

        if (ticks.isNotEmpty()) {
            synchronized(tickCache) {
                tickCache[cacheKey] = Pair(System.currentTimeMillis(), ArrayList(ticks))
            }
        }
        return ticks
    }

    private fun getTicks(geckoId: String, vsCurrency: String, days: Int): ArrayList<Tick> {
        val cacheKey = "$geckoId/$vsCurrency/$days"
        synchronized(tickCache) {
            tickCache[cacheKey]?.let { (time, ticks) ->
                if (System.currentTimeMillis() - time < TICK_CACHE_MS) {
                    return ArrayList(ticks)
                }
            }
        }

        val ticks = ArrayList<Tick>()
        val body = httpGetJsonCached("$API_ROOT/coins/$geckoId/ohlc?vs_currency=$vsCurrency&days=$days",
                "ohlc_${geckoId}_${vsCurrency}_$days")
                ?: return ticks
        val candles: Array<DoubleArray> = try {
            gson.fromJson(body, Array<DoubleArray>::class.java)
        } catch (e: Exception) {
            println("Failed to parse OHLC: ${e.message}")
            return ticks
        }

        // CoinGecko OHLC carries no volume; use the rolling 24h volume series from
        // market_chart so volume-based indicators still have a real signal.
        val volumes = getVolumeSeries(geckoId, vsCurrency, days)

        // CoinGecko stamps each candle with its close time; the spacing between
        // candles is the period (30 min / 4 h / 4 d depending on the window).
        val periodMs = if (candles.size >= 2 && candles[0].isNotEmpty() && candles[1].isNotEmpty())
            Math.max(60_000L, candles[1][0].toLong() - candles[0][0].toLong()) else 30 * 60_000L
        val period = org.threeten.bp.Duration.ofMillis(periodMs)

        var lastTick: Tick? = null
        for (candle in candles) {
            if (candle.size < 5) continue
            val timeMs = candle[0].toLong()
            var open = candle[1]
            val high = candle[2]
            val low = candle[3]
            val close = candle[4]
            val volume = nearestVolume(volumes, timeMs)

            val z = Instant.ofEpochMilli(timeMs).atZone(ZoneId.systemDefault())
            // Stitch open to the previous close so the chart has no gaps
            if (lastTick != null && !lastTick.closePrice.isEqual(Decimal.valueOf(open))) {
                open = lastTick.closePrice.toDouble()
            }
            val currentTick = BaseTick(period, z,
                    Decimal.valueOf(open),
                    Decimal.valueOf(high),
                    Decimal.valueOf(low),
                    Decimal.valueOf(close),
                    Decimal.valueOf(volume))
            // Filter out bad data if we get a zero value
            if (currentTick.closePrice.isEqual(Decimal.valueOf(0)) or currentTick.minPrice.isEqual(Decimal.valueOf(0))) {
                if (lastTick != null)
                    ticks.add(lastTick)
            } else {
                ticks.add(currentTick)
                lastTick = currentTick
            }
        }
        println("Parsed ${ticks.size} candles for $geckoId/$vsCurrency days=$days")

        if (ticks.isNotEmpty()) {
            synchronized(tickCache) {
                tickCache[cacheKey] = Pair(System.currentTimeMillis(), ArrayList(ticks))
            }
        }
        return ticks
    }

    private fun getVolumeSeries(geckoId: String, vsCurrency: String, days: Int): List<DoubleArray> {
        val body = httpGetJsonCached("$API_ROOT/coins/$geckoId/market_chart?vs_currency=$vsCurrency&days=$days",
                "vol_${geckoId}_${vsCurrency}_$days")
                ?: return emptyList()
        return try {
            val obj: JsonObject = JsonParser.parseString(body).asJsonObject
            gson.fromJson(obj.get("total_volumes"), Array<DoubleArray>::class.java).toList()
        } catch (e: Exception) {
            emptyList()
        }
    }

    private fun nearestVolume(volumes: List<DoubleArray>, timeMs: Long): Double {
        if (volumes.isEmpty()) return 0.0
        var best = volumes[0]
        var bestDiff = Long.MAX_VALUE
        for (v in volumes) {
            if (v.size < 2) continue
            val diff = Math.abs(v[0].toLong() - timeMs)
            if (diff < bestDiff) {
                bestDiff = diff
                best = v
            }
        }
        return if (best.size >= 2) best[1] else 0.0
    }

    fun getCurrentValue(coin: String, exchange: String, currency: String): Float {
        val geckoId = geckoIdFor(coin) ?: return 0.0F
        val cur = currency.toLowerCase()

        synchronized(priceCache) {
            priceCache[geckoId]?.let { (time, prices) ->
                if (System.currentTimeMillis() - time < PRICE_CACHE_MS) {
                    return prices[cur] ?: 0.0F
                }
            }
        }

        // Several callers ask at once on startup; let one fetch and the rest reuse it
        synchronized(priceFetchLock) {
            synchronized(priceCache) {
                priceCache[geckoId]?.let { (time, prices) ->
                    if (System.currentTimeMillis() - time < PRICE_CACHE_MS) {
                        return prices[cur] ?: 0.0F
                    }
                }
            }
            return fetchCurrentValue(geckoId, cur)
        }
    }

    private val priceFetchLock = Any()

    // Last price from the already-loaded market catalog (USD only)
    private fun catalogUsdPrice(geckoId: String): Float? =
            data.marketCapList?.data?.firstOrNull { it.slug == geckoId }?.quote?.usd?.price?.toFloat()

    private fun fetchCurrentValue(geckoId: String, cur: String): Float {
        val body = httpGetJson("$API_ROOT/simple/price?ids=$geckoId&vs_currencies=usd,btc,eth")
        if (body == null) {
            // Rate limited or offline: fall back to the catalog's USD price and
            // cache the result so a failing endpoint isn't hammered every poll
            val fallback = HashMap<String, Float>()
            catalogUsdPrice(geckoId)?.let { fallback["usd"] = it }
            synchronized(priceCache) {
                priceCache[geckoId] = Pair(System.currentTimeMillis(), fallback)
            }
            return fallback[cur] ?: 0.0F
        }
        return try {
            val obj = JsonParser.parseString(body).asJsonObject.getAsJsonObject(geckoId)
            val prices = HashMap<String, Float>()
            for ((key, value) in obj.entrySet()) {
                prices[key] = value.asFloat
            }
            synchronized(priceCache) {
                priceCache[geckoId] = Pair(System.currentTimeMillis(), prices)
            }
            prices[cur] ?: 0.0F
        } catch (e: Exception) {
            0.0F
        }
    }

    fun getUSDValue(coin: String, exchange: String): Float {
        return getCurrentValue(coin, exchange, "usd")
    }

    fun getMarketCapV2(): CryptoList? {
        if (data.marketCapList == null) {
            initCoinsGecko()
        }
        return data.marketCapList
    }

    fun getMarketSummary(): List<MarketData> {
        val allCoinData = ArrayList<MarketData>()
        data.marketCapList?.data?.forEach { datum ->
            allCoinData.add(MarketData(
                    "CoinGecko",
                    (datum.symbol ?: "") + "/USD",
                    datum.quote?.usd?.price ?: 0.0,
                    datum.quote?.usd?.percentChange24h ?: 0.0))
        }
        return allCoinData.sortedByDescending { it.percentChange }
    }

    // Exchange lists are populated up front by initCoinsGecko; kept for API compatibility.
    fun initExchangesForCoin(coinSymbol: String) = Unit
}
