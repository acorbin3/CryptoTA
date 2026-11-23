package com.backflippedstudios.crypto_ta

import com.backflippedstudios.crypto_ta.data.DataSource
import com.backflippedstudios.crypto_ta.xaxisformats.XAxisValueFormatter
import org.junit.Assert.assertEquals
import org.junit.Test
import org.ta4j.core.BaseTick
import org.ta4j.core.Decimal
import org.ta4j.core.Tick
import org.threeten.bp.Duration
import org.threeten.bp.ZoneId
import org.threeten.bp.ZonedDateTime

class CandleFixesTest {

    // n one-minute candles starting at 2026-01-01 00:00 UTC; candle i runs
    // open=i, high=i+2, low=i-1, close=i+1, volume=10
    private fun minuteTicks(n: Int): ArrayList<Tick> {
        val ticks = ArrayList<Tick>()
        val start = ZonedDateTime.of(2026, 1, 1, 0, 0, 0, 0, ZoneId.of("UTC"))
        for (i in 0 until n) {
            ticks.add(BaseTick(Duration.ofMinutes(1), start.plusMinutes(i + 1L),
                    Decimal.valueOf(i.toDouble()),
                    Decimal.valueOf(i + 2.0),
                    Decimal.valueOf(i - 1.0),
                    Decimal.valueOf(i + 1.0),
                    Decimal.valueOf(10.0)))
        }
        return ticks
    }

    @Test
    fun threeMinuteCandlesAreBuiltFromOneMinuteCandles() {
        val out = DataSource().aggregateTicks(minuteTicks(9), 180)
        assertEquals(3, out.size)
        val second = out[1]
        assertEquals(3.0, second.openPrice.toDouble(), 0.0)
        assertEquals(7.0, second.maxPrice.toDouble(), 0.0)
        assertEquals(2.0, second.minPrice.toDouble(), 0.0)
        assertEquals(6.0, second.closePrice.toDouble(), 0.0)
        assertEquals(30.0, second.volume.toDouble(), 0.0)
        // The label uses beginTime: it must be the bucket start on the same day
        assertEquals(ZonedDateTime.of(2026, 1, 1, 0, 3, 0, 0, ZoneId.of("UTC")), second.beginTime)
        assertEquals(Duration.ofMinutes(3), second.timePeriod)
    }

    @Test
    fun sameOrSmallerIntervalIsLeftAlone() {
        val ticks = minuteTicks(5)
        assertEquals(5, DataSource().aggregateTicks(ticks, 60).size)
    }

    @Test
    fun weeklyBucketsStartOnMonday() {
        // 14 daily candles from Thursday 2026-01-01
        val ticks = ArrayList<Tick>()
        val start = ZonedDateTime.of(2026, 1, 1, 0, 0, 0, 0, ZoneId.of("UTC"))
        for (i in 0 until 14) {
            ticks.add(BaseTick(Duration.ofDays(1), start.plusDays(i + 1L),
                    Decimal.valueOf(1.0), Decimal.valueOf(2.0), Decimal.valueOf(0.5),
                    Decimal.valueOf(1.5), Decimal.valueOf(1.0)))
        }
        val out = DataSource().aggregateTicks(ticks, 7L * 24 * 60 * 60)
        // Thu-Sun, Mon-Sun, Mon-Wed
        assertEquals(3, out.size)
        assertEquals(ZonedDateTime.of(2026, 1, 5, 0, 0, 0, 0, ZoneId.of("UTC")), out[1].beginTime)
        assertEquals(7.0, out[1].volume.toDouble(), 0.0)
    }

    @Test
    fun hourLabelsUseTwelveHourClock() {
        assertEquals(12, XAxisValueFormatter.hour12H(0))
        assertEquals(1, XAxisValueFormatter.hour12H(1))
        assertEquals(11, XAxisValueFormatter.hour12H(11))
        assertEquals(12, XAxisValueFormatter.hour12H(12))
        assertEquals(1, XAxisValueFormatter.hour12H(13))
        assertEquals(11, XAxisValueFormatter.hour12H(23))
    }
}

class SeriesCandleTest {
    private val utc = ZoneId.of("UTC")

    @Test
    fun hourlyPointsBecomeDistinctCandleSizes() {
        // 48 hourly points from 2026-01-01 00:00 UTC, price = hour index + 100
        val start = ZonedDateTime.of(2026, 1, 1, 0, 0, 0, 0, utc).toEpochSecond() * 1000.0
        val prices = (0 until 48).map { doubleArrayOf(start + it * 3_600_000.0, 100.0 + it) }
        val volumes = (0 until 48).map { doubleArrayOf(start + it * 3_600_000.0, 1000.0 + it) }
        val source = DataSource()

        val sixHour = source.buildTicksFromSeries(prices, volumes, 6 * 3600L, utc)
        val daily = source.buildTicksFromSeries(prices, volumes, 24 * 3600L, utc)
        assertEquals(8, sixHour.size)
        assertEquals(2, daily.size)

        // Second 6h candle: points 106..111, opens at the previous close (105)
        val c = sixHour[1]
        assertEquals(105.0, c.openPrice.toDouble(), 0.0)
        assertEquals(111.0, c.maxPrice.toDouble(), 0.0)
        assertEquals(105.0, c.minPrice.toDouble(), 0.0)
        assertEquals(111.0, c.closePrice.toDouble(), 0.0)
        assertEquals(ZonedDateTime.of(2026, 1, 1, 6, 0, 0, 0, utc), c.beginTime)
        // Rolling volume as of the candle's end (12:00 -> point 12)
        assertEquals(1012.0, c.volume.toDouble(), 0.0)
    }

    @Test
    fun catalogFillsCoinsWithoutMarketData() {
        DataSource.data.coins.clear()
        val ok = DataSource().applyCatalog(
                """[{"id":"bitcoin","symbol":"btc","name":"Bitcoin","market_cap_rank":1},
                   {"id":"ethereum","symbol":"eth","name":"Ethereum","market_cap_rank":2}]""")
        assertEquals(true, ok)
        assertEquals("ethereum", DataSource.data.coins["eth"]?.url)
        assertEquals(3, DataSource.data.coins["btc"]?.exchanges?.size)
        DataSource.data.coins.clear()
    }
}
