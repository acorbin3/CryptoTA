package com.backflippedstudios.crypto_ta.data

import android.content.Context
import androidx.work.Worker
import androidx.work.WorkerParameters

/**
 * Keeps the on-disk coin list / market data warm so the app opens with recent
 * data and usually has no reason to hit the network at launch.
 */
class MarketRefreshWorker(context: Context, params: WorkerParameters) : Worker(context, params) {

    override fun doWork(): Result {
        DataSource.appContext = applicationContext
        val source = DataSource()
        // Another run or the app itself may have refreshed it already
        if (source.marketsCacheAgeMs() < MIN_REFRESH_GAP_MS) return Result.success()
        return if (source.initCoinsGecko()) Result.success() else Result.retry()
    }

    companion object {
        const val UNIQUE_NAME = "market_refresh"
        const val INTERVAL_HOURS = 3L
        private const val MIN_REFRESH_GAP_MS = 30 * 60_000L
    }
}
