package com.backflippedstudios.crypto_ta

import org.junit.Assert.assertTrue
import org.junit.Test
import org.ta4j.core.BaseTick
import org.ta4j.core.BaseTimeSeries
import org.ta4j.core.Decimal
import org.ta4j.core.Indicator
import org.ta4j.core.Tick
import org.ta4j.core.TimeSeries
import org.ta4j.core.indicators.AroonDownIndicator
import org.ta4j.core.indicators.AroonOscillatorIndicator
import org.ta4j.core.indicators.AroonUpIndicator
import org.ta4j.core.indicators.AwesomeOscillatorIndicator
import org.ta4j.core.indicators.CCIIndicator
import org.ta4j.core.indicators.CMOIndicator
import org.ta4j.core.indicators.ChandelierExitLongIndicator
import org.ta4j.core.indicators.ChandelierExitShortIndicator
import org.ta4j.core.indicators.CoppockCurveIndicator
import org.ta4j.core.indicators.DPOIndicator
import org.ta4j.core.indicators.EMAIndicator
import org.ta4j.core.indicators.FisherIndicator
import org.ta4j.core.indicators.HMAIndicator
import org.ta4j.core.indicators.KAMAIndicator
import org.ta4j.core.indicators.MACDIndicator
import org.ta4j.core.indicators.MassIndexIndicator
import org.ta4j.core.indicators.PPOIndicator
import org.ta4j.core.indicators.ParabolicSarIndicator
import org.ta4j.core.indicators.RAVIIndicator
import org.ta4j.core.indicators.ROCIndicator
import org.ta4j.core.indicators.RSIIndicator
import org.ta4j.core.indicators.RandomWalkIndexHighIndicator
import org.ta4j.core.indicators.RandomWalkIndexLowIndicator
import org.ta4j.core.indicators.SMAIndicator
import org.ta4j.core.indicators.StochasticOscillatorDIndicator
import org.ta4j.core.indicators.StochasticOscillatorKIndicator
import org.ta4j.core.indicators.TrailingStopLossIndicator
import org.ta4j.core.indicators.UlcerIndexIndicator
import org.ta4j.core.indicators.WilliamsRIndicator
import org.ta4j.core.indicators.ZLEMAIndicator
import org.ta4j.core.indicators.adx.AverageDirectionalMovementIndicator
import org.ta4j.core.indicators.adx.DirectionalMovementMinusIndicator
import org.ta4j.core.indicators.adx.DirectionalMovementPlusIndicator
import org.ta4j.core.indicators.bollinger.BollingerBandWidthIndicator
import org.ta4j.core.indicators.bollinger.BollingerBandsLowerIndicator
import org.ta4j.core.indicators.bollinger.BollingerBandsMiddleIndicator
import org.ta4j.core.indicators.bollinger.BollingerBandsUpperIndicator
import org.ta4j.core.indicators.bollinger.PercentBIndicator
import org.ta4j.core.indicators.helpers.ClosePriceIndicator
import org.ta4j.core.indicators.ichimoku.IchimokuChikouSpanIndicator
import org.ta4j.core.indicators.ichimoku.IchimokuKijunSenIndicator
import org.ta4j.core.indicators.ichimoku.IchimokuSenkouSpanAIndicator
import org.ta4j.core.indicators.ichimoku.IchimokuSenkouSpanBIndicator
import org.ta4j.core.indicators.ichimoku.IchimokuTenkanSenIndicator
import org.ta4j.core.indicators.keltner.KeltnerChannelLowerIndicator
import org.ta4j.core.indicators.keltner.KeltnerChannelMiddleIndicator
import org.ta4j.core.indicators.keltner.KeltnerChannelUpperIndicator
import org.ta4j.core.indicators.pivotpoints.DeMarkPivotPointIndicator
import org.ta4j.core.indicators.pivotpoints.DeMarkReversalIndicator
import org.ta4j.core.indicators.pivotpoints.FibonacciReversalIndicator
import org.ta4j.core.indicators.pivotpoints.PivotLevel
import org.ta4j.core.indicators.pivotpoints.PivotPointIndicator
import org.ta4j.core.indicators.pivotpoints.StandardReversalIndicator
import org.ta4j.core.indicators.pivotpoints.TimeLevel
import org.ta4j.core.indicators.statistics.PeriodicalGrowthRateIndicator
import org.ta4j.core.indicators.statistics.SimpleLinearRegressionIndicator
import org.ta4j.core.indicators.statistics.StandardDeviationIndicator
import org.ta4j.core.indicators.statistics.StandardErrorIndicator
import org.ta4j.core.indicators.statistics.VarianceIndicator
import org.ta4j.core.indicators.volume.AccumulationDistributionIndicator
import org.ta4j.core.indicators.volume.ChaikinMoneyFlowIndicator
import org.ta4j.core.indicators.volume.MVWAPIndicator
import org.ta4j.core.indicators.volume.NVIIndicator
import org.ta4j.core.indicators.volume.OnBalanceVolumeIndicator
import org.ta4j.core.indicators.volume.PVIIndicator
import org.ta4j.core.indicators.volume.VWAPIndicator
import org.threeten.bp.Duration
import org.threeten.bp.ZoneId
import org.threeten.bp.ZonedDateTime
import java.io.File
import java.util.Random
import kotlin.math.absoluteValue

/**
 * Dumps golden values for the Flutter port of the TA math
 * (flutter_app/lib/ta). Every overlay is run through the vendored ta4j with
 * the wiring TechnicalAnalysis.kt uses (TechnicalAnalysis itself needs the
 * Android UI singletons, so the calls are repeated here), keyed by the Dart
 * `OverlayKind` name, and written with the candles to
 * flutter_app/test/golden/ta_golden.json. flutter_app/test/ta_golden_test.dart
 * replays the candles through the Dart code and compares.
 *
 * Regenerate: ./gradlew :app:testDebugUnitTest --tests '*GoldenDumpTest*'
 */
class GoldenDumpTest {

    private val utc = ZoneId.of("UTC")

    /** One overlay run: lines in the order of the Dart OverlayDef.lines. */
    private class Out(
            val kind: String,
            val params: List<Double>,
            val weeklyPivots: Boolean,
            val lines: List<List<Double?>>,
            val shifts: List<Int>)

    private fun round2(v: Double): Double = Math.round(v * 100.0) / 100.0

    /** Seeded random walk with realistic OHLCV, prices to the cent. */
    private fun buildTicks(n: Int, period: Duration, start: ZonedDateTime, seed: Long,
                           startPrice: Double, volatility: Double): ArrayList<Tick> {
        val rnd = Random(seed)
        val ticks = ArrayList<Tick>()
        var prev = startPrice
        var end = start
        for (i in 0 until n) {
            end = end.plus(period)
            val open = prev
            val close = round2(open * (1.0 + rnd.nextGaussian() * volatility))
            val high = round2(Math.max(open, close) * (1.0 + Math.abs(rnd.nextGaussian()) * volatility * 0.5) + 0.01)
            val low = round2(Math.min(open, close) * (1.0 - Math.abs(rnd.nextGaussian()) * volatility * 0.5) - 0.01)
            val volume = round2(500.0 + rnd.nextDouble() * 9500.0)
            ticks.add(BaseTick(period, end,
                    Decimal.valueOf(open), Decimal.valueOf(high), Decimal.valueOf(low),
                    Decimal.valueOf(close), Decimal.valueOf(volume)))
            prev = close
        }
        return ticks
    }

    private fun clean(d: Double): Double? = if (d.isNaN() || d.isInfinite()) null else d

    /** Evaluates in index order, exactly like the loops in TechnicalAnalysis.kt. */
    private fun vals(ind: Indicator<Decimal>, n: Int): List<Double?> =
            (0 until n).map { clean(ind.getValue(it).toDouble()) }

    private fun nulls(n: Int): List<Double?> = List(n) { null }

    // ---- wiring, one function per TechnicalAnalysis.updateXxx -------------

    private fun zigZag(ts: TimeSeries, thresholdPercent: Double): List<Double?> {
        // Verbatim TechnicalAnalysis.updateZigZag; entries land in a per-candle
        // array (a later entry at the same x wins).
        val n = ts.tickCount
        val out = arrayOfNulls<Double>(n)
        val closePrice = ClosePriceIndicator(ts)
        var swingHigh = false
        var swingLow = false
        var observationLow = ts.getTick(0).closePrice
        var obsLowIndex = 0
        var observationHigh = ts.getTick(0).closePrice
        var obsHighIndex = 0
        for (i in 0..n - 1) {
            if (i == 0) {
                out[i] = closePrice.getValue(i).toDouble()
                continue
            }
            if (ts.getTick(i).maxPrice.isGreaterThan(observationHigh)) {
                observationHigh = ts.getTick(i).maxPrice
                obsHighIndex = i
                if (!swingLow && observationHigh.minus(observationLow)
                                .dividedBy(observationLow)
                                .multipliedBy(Decimal.HUNDRED)
                                .isGreaterThanOrEqual(Decimal.valueOf(thresholdPercent))) {
                    out[obsLowIndex] = observationLow.toDouble()
                    swingHigh = false
                    swingLow = true
                }
                if (swingLow) observationLow = observationHigh
            } else if (ts.getTick(i).minPrice.isLessThan(observationLow)) {
                observationLow = ts.getTick(i).minPrice
                obsLowIndex = i
                if (!swingHigh && observationHigh.minus(observationLow)
                                .dividedBy(observationLow)
                                .multipliedBy(Decimal.HUNDRED)
                                .isGreaterThanOrEqual(Decimal.valueOf(thresholdPercent))) {
                    out[obsHighIndex] = observationHigh.toDouble()
                    swingHigh = true
                    swingLow = false
                }
                if (swingHigh) observationHigh = observationLow
            }
        }
        if (swingLow) {
            out[obsHighIndex] = observationHigh.toDouble()
        } else {
            out[obsLowIndex] = observationLow.toDouble()
        }
        return out.toList()
    }

    private fun keltner(ts: TimeSeries, timeFrame: Int, ratio: Int): List<List<Double?>> {
        val n = ts.tickCount
        val km = KeltnerChannelMiddleIndicator(ClosePriceIndicator(ts), timeFrame)
        val kl = KeltnerChannelLowerIndicator(km, Decimal.valueOf(ratio), timeFrame)
        val ku = KeltnerChannelUpperIndicator(km, Decimal.valueOf(ratio), timeFrame)
        val m = arrayOfNulls<Double>(n)
        val u = arrayOfNulls<Double>(n)
        val l = arrayOfNulls<Double>(n)
        for (i in 0 until n) {
            val kuVal = ku.getValue(i).toDouble().toFloat()
            val kmVal = km.getValue(i).toDouble().toFloat()
            val klVal = kl.getValue(i).toDouble().toFloat()
            val percKUKM = kuVal / kmVal
            val percKLKM = kmVal / klVal
            if (percKLKM.absoluteValue <= 1.05 && percKUKM.absoluteValue <= 1.05) {
                u[i] = clean(ku.getValue(i).toDouble())
                m[i] = clean(km.getValue(i).toDouble())
                l[i] = clean(kl.getValue(i).toDouble())
            }
        }
        return listOf(m.toList(), u.toList(), l.toList())
    }

    private fun ichimoku(ts: TimeSeries, conversionPeriod: Int, basePeriod: Int,
                         leadingPeriod: Int, laggingPeriod: Int): Pair<List<List<Double?>>, List<Int>> {
        val n = ts.tickCount
        val shifts = listOf(laggingPeriod, laggingPeriod, 0, 0, -leadingPeriod)
        if (n in 1..51) {
            return Pair(List(5) { nulls(n) }, shifts)
        }
        val conversionData = IchimokuTenkanSenIndicator(ts, conversionPeriod)
        val baseData = IchimokuKijunSenIndicator(ts, basePeriod)
        val leadingAData = IchimokuSenkouSpanAIndicator(ts, conversionPeriod, basePeriod)
        val leadingBData = IchimokuSenkouSpanBIndicator(ts, leadingPeriod)
        val laggingData = IchimokuChikouSpanIndicator(ts, laggingPeriod)
        val lagging = (0 until n).map { j ->
            if (j >= leadingPeriod) clean(laggingData.getValue(j).toDouble()) else null
        }
        return Pair(listOf(vals(leadingAData, n), vals(leadingBData, n),
                vals(conversionData, n), vals(baseData, n), lagging), shifts)
    }

    private fun bollingerWidth(close: ClosePriceIndicator, timeFrame: Int, n: Int): List<Double?> {
        val middle = BollingerBandsMiddleIndicator(SMAIndicator(close, timeFrame))
        val sd = StandardDeviationIndicator(close, timeFrame)
        val upper = BollingerBandsUpperIndicator(middle, sd)
        val lower = BollingerBandsLowerIndicator(middle, sd)
        return vals(BollingerBandWidthIndicator(upper, middle, lower), n)
    }

    /** [p] is in the order of the Dart OverlayDef.params. */
    private fun compute(kind: String, ticks: List<Tick>, p: List<Double>, weekly: Boolean): Out {
        val ts: TimeSeries = BaseTimeSeries(ArrayList(ticks))
        val close = ClosePriceIndicator(ts)
        val n = ts.tickCount
        val level = if (weekly) TimeLevel.WEEK else TimeLevel.DAY
        fun i(index: Int) = p[index].toInt()
        var shifts: List<Int>? = null

        val lines: List<List<Double?>> = when (kind) {
            "volumeBars" -> listOf(ticks.map { clean(it.volume.toDouble()) })
            "averageDirectionalIndex" -> listOf(
                    vals(AverageDirectionalMovementIndicator(ts, i(0)), n),
                    vals(DirectionalMovementMinusIndicator(ts, i(0)), n),
                    vals(DirectionalMovementPlusIndicator(ts, i(0)), n))
            "accumulationDistribution" -> listOf(vals(AccumulationDistributionIndicator(ts), n))
            "awesomeOscillator" -> listOf(vals(AwesomeOscillatorIndicator(close, i(0), i(1)), n))
            "aroonUpDown" -> listOf(vals(AroonUpIndicator(ts, i(0)), n), vals(AroonDownIndicator(ts, i(0)), n))
            "aroonOscillator" -> listOf(vals(AroonOscillatorIndicator(ts, i(0)), n))
            "chaikinMoneyFlow" -> listOf(vals(ChaikinMoneyFlowIndicator(ts, i(0)), n))
            "chandeMomentumOscillator" -> listOf(vals(CMOIndicator(close, i(0)), n))
            "cci" -> listOf(vals(CCIIndicator(ts, i(0)), n))
            // Overlay.kt: timeFrame = timeFrame2 = timeFrame3 = 0, so all three
            // getters hand back the first value.
            "coppockCurve" -> listOf(vals(CoppockCurveIndicator(close, i(0), i(0), i(0)), n))
            "dpo" -> {
                val dpo = DPOIndicator(close, i(0))
                val timeShift = i(0) / 2 + 1
                listOf((0 until n).map { if (it < timeShift) 0.0 else clean(dpo.getValue(it).toDouble()) })
            }
            "fisherTransform" -> listOf(vals(FisherIndicator(close, i(0)), n))
            // Overlay.kt: timeFrame = timeFrame2 = 0; updateMassIndex(timeFrame, emaTimeframe)
            // then calls MassIndexIndicator(ts, emaTimeframe, timeFrame).
            "massIndex" -> listOf(vals(MassIndexIndicator(ts, i(0), i(0)), n))
            "randomWalkIndex" -> listOf(
                    vals(RandomWalkIndexHighIndicator(ts, i(0)), n),
                    vals(RandomWalkIndexLowIndicator(ts, i(1)), n))
            "ppo" -> {
                val ppo = PPOIndicator(close, i(0), i(1))
                listOf(vals(ppo, n), vals(EMAIndicator(ppo, i(2)), n))
            }
            "stochasticOscillator" -> {
                val sok = StochasticOscillatorKIndicator(ts, i(0))
                val sod = StochasticOscillatorDIndicator(SMAIndicator(sok, i(1)))
                listOf(vals(sok, n), vals(sod, n))
            }
            "rateOfChange" -> listOf(vals(ROCIndicator(close, i(0)), n))
            "rsi" -> listOf(vals(RSIIndicator(close, i(0)), n))
            "williamsR" -> listOf(vals(WilliamsRIndicator(ts, i(0)), n))
            "ulcerIndex" -> listOf(vals(UlcerIndexIndicator(close, i(0)), n))
            "positiveVolume" -> listOf(vals(PVIIndicator(ts), n))
            "periodicalGrowthRate" -> listOf(vals(PeriodicalGrowthRateIndicator(close, i(0)), n))
            "macd" -> {
                val macd = MACDIndicator(close, i(0), i(1))
                val signal = EMAIndicator(macd, 9)
                val m = vals(macd, n)
                val s = vals(signal, n)
                listOf(m, s, (0 until n).map { if (m[it] == null || s[it] == null) null else m[it]!! - s[it]!! })
            }
            "negativeVolume" -> listOf(vals(NVIIndicator(ts), n))
            "onBalanceVolume" -> listOf(vals(OnBalanceVolumeIndicator(ts), n))
            "ravi" -> listOf(vals(RAVIIndicator(close, i(0), i(1)), n))
            "trailingStopLoss" -> listOf(vals(
                    TrailingStopLossIndicator(close, Decimal.valueOf(i(0)), Decimal.valueOf(i(1))), n))
            "simpleLinearRegression" -> listOf(vals(SimpleLinearRegressionIndicator(close, i(0)), n))
            "standardDeviation" -> listOf(vals(StandardDeviationIndicator(close, i(0)), n))
            "standardError" -> listOf(vals(StandardErrorIndicator(close, i(0)), n))
            "variance" -> listOf(vals(VarianceIndicator(close, i(0)), n))
            "pivotPoint" -> {
                val data = PivotPointIndicator(ts, level)
                listOf(vals(data, n),
                        vals(StandardReversalIndicator(data, PivotLevel.RESISTANCE_1), n),
                        vals(StandardReversalIndicator(data, PivotLevel.RESISTANCE_2), n),
                        vals(StandardReversalIndicator(data, PivotLevel.RESISTANCE_3), n),
                        vals(StandardReversalIndicator(data, PivotLevel.SUPPORT_1), n),
                        vals(StandardReversalIndicator(data, PivotLevel.SUPPORT_2), n),
                        vals(StandardReversalIndicator(data, PivotLevel.SUPPORT_3), n))
            }
            "deMarkPivotPoint" -> {
                val data = DeMarkPivotPointIndicator(ts, level)
                listOf(vals(data, n),
                        vals(DeMarkReversalIndicator(data, DeMarkReversalIndicator.DeMarkPivotLevel.RESISTANCE), n),
                        vals(DeMarkReversalIndicator(data, DeMarkReversalIndicator.DeMarkPivotLevel.SUPPORT), n))
            }
            "fibonacciReversalResistance", "fibonacciReversalSupport" -> {
                val type = if (kind == "fibonacciReversalResistance")
                    FibonacciReversalIndicator.FibReversalTyp.RESISTANCE
                else FibonacciReversalIndicator.FibReversalTyp.SUPPORT
                val data = PivotPointIndicator(ts, level)
                // The parent kind holds the pivot itself; D_FRx_1..4 are Factor4, 1, 2, 3.
                listOf(vals(data, n),
                        vals(FibonacciReversalIndicator(data, FibonacciReversalIndicator.FibonacciFactor.Factor4, type), n),
                        vals(FibonacciReversalIndicator(data, FibonacciReversalIndicator.FibonacciFactor.Factor1, type), n),
                        vals(FibonacciReversalIndicator(data, FibonacciReversalIndicator.FibonacciFactor.Factor2, type), n),
                        vals(FibonacciReversalIndicator(data, FibonacciReversalIndicator.FibonacciFactor.Factor3, type), n))
            }
            "bollingerBands" -> {
                val middle = BollingerBandsMiddleIndicator(SMAIndicator(close, i(0)))
                val sd = StandardDeviationIndicator(close, i(0))
                listOf(vals(middle, n),
                        vals(BollingerBandsUpperIndicator(middle, sd), n),
                        vals(BollingerBandsLowerIndicator(middle, sd), n))
            }
            "bollingerBandWidth" -> listOf(bollingerWidth(close, i(0), n))
            "bollingerBandPercentB" -> listOf(vals(PercentBIndicator(close, i(0), Decimal.valueOf(i(1))), n))
            // The app means to pass the ratio here (it actually reads it off the
            // wrong overlay row and gets 0 or -1); the port uses the ratio.
            "chandelierExitLong" -> listOf(vals(ChandelierExitLongIndicator(ts, i(0), Decimal.valueOf(p[1])), n))
            "chandelierExitShort" -> listOf(vals(ChandelierExitShortIndicator(ts, i(0), Decimal.valueOf(p[1])), n))
            "exponentialMa" -> listOf(vals(EMAIndicator(close, i(0)), n))
            "exponentialMaRibbon" -> (20..55 step 5).map { vals(EMAIndicator(close, it), n) }
            "hullMovingAverage" -> listOf(vals(HMAIndicator(close, i(0)), n))
            "ichimokuCloud" -> {
                val r = ichimoku(ts, i(0), i(1), i(2), i(3))
                shifts = r.second
                r.first
            }
            "kaufmanAdaptiveMa" -> listOf(vals(KAMAIndicator(close, i(0), i(1), i(2)), n))
            "keltnerChannel" -> keltner(ts, i(0), i(1))
            "vwap" -> listOf(vals(VWAPIndicator(ts, i(0)), n))
            "movingVwap" -> listOf(vals(MVWAPIndicator(VWAPIndicator(ts, i(0)), i(0)), n))
            "parabolicSar" -> listOf(vals(
                    ParabolicSarIndicator(ts, Decimal.valueOf(p[0]), Decimal.valueOf(p[1])), n))
            "simpleMovingAverage" -> listOf(vals(SMAIndicator(close, i(0)), n))
            "zigZag" -> listOf(zigZag(ts, p[0]))
            "zeroLagEma" -> listOf(vals(ZLEMAIndicator(close, i(0)), n))
            else -> throw IllegalArgumentException("unknown kind $kind")
        }
        return Out(kind, p, weekly, lines, shifts ?: List(lines.size) { 0 })
    }

    /** Dart OverlayKind name -> default params from flutter_app/lib/ta/overlay_defs.dart. */
    private val defaults: List<Pair<String, List<Double>>> = listOf(
            "volumeBars" to listOf(),
            "averageDirectionalIndex" to listOf(14.0),
            "accumulationDistribution" to listOf(),
            "awesomeOscillator" to listOf(5.0, 34.0),
            "aroonUpDown" to listOf(25.0),
            "aroonOscillator" to listOf(14.0),
            "chaikinMoneyFlow" to listOf(20.0),
            "chandeMomentumOscillator" to listOf(9.0),
            "cci" to listOf(20.0),
            "coppockCurve" to listOf(14.0, 11.0, 10.0),
            "dpo" to listOf(20.0),
            "fisherTransform" to listOf(9.0),
            "massIndex" to listOf(10.0, 9.0),
            "randomWalkIndex" to listOf(9.0, 9.0),
            "ppo" to listOf(12.0, 26.0, 9.0),
            "stochasticOscillator" to listOf(14.0, 3.0),
            "rateOfChange" to listOf(5.0),
            "rsi" to listOf(14.0),
            "williamsR" to listOf(14.0),
            "ulcerIndex" to listOf(9.0),
            "positiveVolume" to listOf(),
            "periodicalGrowthRate" to listOf(10.0),
            "macd" to listOf(12.0, 26.0),
            "negativeVolume" to listOf(),
            "onBalanceVolume" to listOf(),
            "ravi" to listOf(7.0, 65.0),
            "trailingStopLoss" to listOf(3.0, 21.0),
            "simpleLinearRegression" to listOf(10.0),
            "standardDeviation" to listOf(10.0),
            "standardError" to listOf(10.0),
            "variance" to listOf(10.0),
            "pivotPoint" to listOf(),
            "deMarkPivotPoint" to listOf(),
            "fibonacciReversalSupport" to listOf(),
            "fibonacciReversalResistance" to listOf(),
            "bollingerBands" to listOf(20.0),
            "bollingerBandWidth" to listOf(20.0),
            "bollingerBandPercentB" to listOf(20.0, 2.0),
            "chandelierExitLong" to listOf(22.0, 3.0),
            "chandelierExitShort" to listOf(22.0, 3.0),
            "exponentialMa" to listOf(20.0),
            "exponentialMaRibbon" to listOf(),
            "hullMovingAverage" to listOf(7.0),
            "ichimokuCloud" to listOf(9.0, 26.0, 52.0, 26.0),
            "kaufmanAdaptiveMa" to listOf(10.0, 2.0, 30.0),
            "keltnerChannel" to listOf(12.0, 2.0),
            "vwap" to listOf(7.0),
            "movingVwap" to listOf(7.0),
            "parabolicSar" to listOf(0.025, 0.05),
            "simpleMovingAverage" to listOf(20.0),
            "zigZag" to listOf(7.0),
            "zeroLagEma" to listOf(7.0))

    /** Non-default parameter sets. */
    private val variants: List<Pair<String, List<Double>>> = listOf(
            "averageDirectionalIndex" to listOf(7.0),
            "awesomeOscillator" to listOf(3.0, 10.0),
            "aroonUpDown" to listOf(10.0),
            "aroonOscillator" to listOf(30.0),
            "chaikinMoneyFlow" to listOf(5.0),
            "cci" to listOf(5.0),
            "coppockCurve" to listOf(8.0, 11.0, 10.0),
            "dpo" to listOf(11.0),
            "fisherTransform" to listOf(5.0),
            "massIndex" to listOf(6.0, 25.0),
            "randomWalkIndex" to listOf(5.0, 14.0),
            "ppo" to listOf(5.0, 20.0, 4.0),
            "stochasticOscillator" to listOf(5.0, 5.0),
            "rsi" to listOf(7.0),
            "williamsR" to listOf(5.0),
            "periodicalGrowthRate" to listOf(7.0),
            "macd" to listOf(5.0, 35.0),
            "ravi" to listOf(3.0, 30.0),
            "trailingStopLoss" to listOf(8.0, 150.0),
            "simpleLinearRegression" to listOf(5.0),
            "standardError" to listOf(3.0),
            "bollingerBands" to listOf(10.0),
            "bollingerBandWidth" to listOf(35.0),
            "bollingerBandPercentB" to listOf(10.0, 3.0),
            "chandelierExitLong" to listOf(10.0, 2.0),
            "chandelierExitShort" to listOf(10.0, 4.5),
            "exponentialMa" to listOf(9.0),
            "hullMovingAverage" to listOf(16.0),
            "ichimokuCloud" to listOf(5.0, 10.0, 30.0, 12.0),
            "kaufmanAdaptiveMa" to listOf(5.0, 3.0, 20.0),
            "keltnerChannel" to listOf(20.0, 1.0),
            "vwap" to listOf(14.0),
            "movingVwap" to listOf(3.0),
            "parabolicSar" to listOf(0.03, 0.2),
            "simpleMovingAverage" to listOf(50.0),
            "zigZag" to listOf(2.5),
            "zeroLagEma" to listOf(14.0))

    private val pivotKinds = setOf("pivotPoint", "deMarkPivotPoint",
            "fibonacciReversalSupport", "fibonacciReversalResistance")

    // ---- JSON -----------------------------------------------------------

    private fun num(d: Double?): String = if (d == null) "null" else d.toString()

    private fun writeFixture(sb: StringBuilder, name: String, ticks: List<Tick>, weeklyDefault: Boolean) {
        sb.append("{\"name\":\"").append(name).append("\",\n\"candles\":[")
        ticks.forEachIndexed { idx, t ->
            if (idx > 0) sb.append(",")
            sb.append("\n{\"time\":").append(t.beginTime.toEpochSecond())
                    .append(",\"period\":").append(t.timePeriod.seconds)
                    .append(",\"open\":").append(num(t.openPrice.toDouble()))
                    .append(",\"high\":").append(num(t.maxPrice.toDouble()))
                    .append(",\"low\":").append(num(t.minPrice.toDouble()))
                    .append(",\"close\":").append(num(t.closePrice.toDouble()))
                    .append(",\"volume\":").append(num(t.volume.toDouble()))
                    .append("}")
        }
        sb.append("],\n\"overlays\":[")

        val outs = ArrayList<Out>()
        for ((kind, params) in defaults) {
            if (kind in pivotKinds) {
                // Both time levels on both fixtures.
                outs.add(compute(kind, ticks, params, false))
                outs.add(compute(kind, ticks, params, true))
            } else {
                outs.add(compute(kind, ticks, params, weeklyDefault))
            }
        }
        for ((kind, params) in variants) {
            outs.add(compute(kind, ticks, params, weeklyDefault))
        }
        outs.forEachIndexed { idx, o ->
            if (idx > 0) sb.append(",")
            sb.append("\n{\"kind\":\"").append(o.kind).append("\"")
                    .append(",\"params\":[").append(o.params.joinToString(",") { num(it) }).append("]")
                    .append(",\"weeklyPivots\":").append(o.weeklyPivots)
                    .append(",\"shifts\":[").append(o.shifts.joinToString(",")).append("]")
                    .append(",\"lines\":[")
            o.lines.forEachIndexed { li, line ->
                if (li > 0) sb.append(",")
                sb.append("\n[").append(line.joinToString(",") { num(it) }).append("]")
            }
            sb.append("]}")
        }

        sb.append("],\n\"backtests\":[")
        Backtester.runAll(ticks).forEachIndexed { idx, r ->
            if (idx > 0) sb.append(",")
            sb.append("\n{\"presetName\":\"").append(r.presetName).append("\"")
                    .append(",\"profitPercent\":").append(num(r.profitPercent))
                    .append(",\"buyHoldPercent\":").append(num(r.buyHoldPercent))
                    .append(",\"maxDrawdownPercent\":").append(num(r.maxDrawdownPercent))
                    .append(",\"winRatePercent\":").append(num(r.winRatePercent))
                    .append(",\"tradeCount\":").append(r.tradeCount)
                    .append(",\"beatBuyHold\":").append(r.beatBuyHold)
                    .append(",\"trades\":[")
                    .append(r.trades.joinToString(",") { "[${it.first},${it.second ?: "null"}]" })
                    .append("]}")
        }
        sb.append("]}")
    }

    private fun goldenFile(): File {
        var dir: File? = File(System.getProperty("user.dir")).absoluteFile
        while (dir != null && !File(dir, "flutter_app").isDirectory) {
            dir = dir.parentFile
        }
        requireNotNull(dir) { "flutter_app not found above ${System.getProperty("user.dir")}" }
        return File(dir, "flutter_app/test/golden/ta_golden.json")
    }

    @Test
    fun dumpGoldenValues() {
        // 400 hourly candles from 2025-12-20: ~17 days, across the year boundary.
        val hourly = buildTicks(400, Duration.ofHours(1),
                ZonedDateTime.of(2025, 12, 20, 0, 0, 0, 0, utc), 20260101L, 100.0, 0.012)
        // 300 daily candles from 2025-10-01: ~43 ISO weeks, across the year boundary.
        val daily = buildTicks(300, Duration.ofDays(1),
                ZonedDateTime.of(2025, 10, 1, 0, 0, 0, 0, utc), 77L, 2500.0, 0.03)

        val sb = StringBuilder()
        sb.append("{\"generator\":\"GoldenDumpTest.kt (vendored ta4j 0.9)\",\n\"fixtures\":[\n")
        writeFixture(sb, "hourly", hourly, false)
        sb.append(",\n")
        writeFixture(sb, "daily", daily, true)
        sb.append("]}\n")

        val file = goldenFile()
        file.parentFile.mkdirs()
        file.writeText(sb.toString())
        println("Wrote ${file.absolutePath} (${file.length()} bytes)")
        assertTrue(file.length() > 0)
    }
}
