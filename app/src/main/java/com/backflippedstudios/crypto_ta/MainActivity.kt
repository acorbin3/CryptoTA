package com.backflippedstudios.crypto_ta

import android.os.Bundle
import androidx.appcompat.app.AppCompatActivity
import com.backflippedstudios.crypto_ta.data.DataSource
import com.backflippedstudios.crypto_ta.frags.DetailedAnalysisFrag
import com.backflippedstudios.crypto_ta.frags.MarketCapFrag
import com.jakewharton.threetenabp.AndroidThreeTen
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.GlobalScope
import kotlinx.coroutines.launch

class MainActivity : AppCompatActivity() {
    lateinit var tab1Frag: DetailedAnalysisFrag
    lateinit var tab2Frag: MarketCapFrag

    object data {
        val dataSource = DataSource()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        println("Loading Main activity")
        setContentView(R.layout.activity_swipable_tabs)
        AndroidThreeTen.init(this)
        Analytics.init(applicationContext)
        DataSource.appContext = applicationContext

        // Background check for saved price alerts (~15 min, the WorkManager minimum)
        androidx.work.WorkManager.getInstance(applicationContext).enqueueUniquePeriodicWork(
                "price_alerts",
                androidx.work.ExistingPeriodicWorkPolicy.KEEP,
                androidx.work.PeriodicWorkRequestBuilder<com.backflippedstudios.crypto_ta.data.PriceAlertWorker>(
                        15, java.util.concurrent.TimeUnit.MINUTES).build())
        // Also check immediately on launch so alerts never feel stale
        if (com.backflippedstudios.crypto_ta.data.PriceAlertStore.load(applicationContext).isNotEmpty()) {
            androidx.work.WorkManager.getInstance(applicationContext).enqueue(
                    androidx.work.OneTimeWorkRequestBuilder<com.backflippedstudios.crypto_ta.data.PriceAlertWorker>()
                            .build())
        }

        // Refresh the cached coin list / market data in the background every few
        // hours so launches start from recent data
        androidx.work.WorkManager.getInstance(applicationContext).enqueueUniquePeriodicWork(
                com.backflippedstudios.crypto_ta.data.MarketRefreshWorker.UNIQUE_NAME,
                androidx.work.ExistingPeriodicWorkPolicy.KEEP,
                androidx.work.PeriodicWorkRequestBuilder<com.backflippedstudios.crypto_ta.data.MarketRefreshWorker>(
                        com.backflippedstudios.crypto_ta.data.MarketRefreshWorker.INTERVAL_HOURS,
                        java.util.concurrent.TimeUnit.HOURS)
                        // The app itself loads the list at launch; first background run comes later
                        .setInitialDelay(com.backflippedstudios.crypto_ta.data.MarketRefreshWorker.INTERVAL_HOURS,
                                java.util.concurrent.TimeUnit.HOURS)
                        .setConstraints(androidx.work.Constraints.Builder()
                                .setRequiredNetworkType(androidx.work.NetworkType.CONNECTED)
                                .build())
                        .build())

        //Init viewPager
        val adapter = ViewPagerAdapter(supportFragmentManager)

        tab1Frag = DetailedAnalysisFrag()
        tab2Frag = MarketCapFrag()

        adapter.addFragment(tab1Frag, tab1Frag.title)
        adapter.addFragment(tab2Frag, tab2Frag.title)
        //To ensure that the first page stays in memory
        val viewPager: CustViewPager = this.viewpager
        viewPager.offscreenPageLimit = 5
        viewPager.adapter = adapter

        tablayout.setupWithViewPager(viewPager)
        if (DataSource.data.coins.isEmpty() || DataSource.data.marketCapList == null) {
            loadCoins()
        }
    }

    private fun loadCoins() {
        // Step 1, synchronous and tiny: the coin catalog (slim disk copy, else
        // the snapshot bundled in the APK). The chart tab can start right away
        // and never waits for the market download.
        MainActivity.data.dataSource.loadCatalogFast()
        val catalogAtStart = HashSet(DataSource.data.coins.keys)

        GlobalScope.launch(Dispatchers.IO) {
            val repo = com.backflippedstudios.crypto_ta.data.CryptoRepository

            // Step 2: last-known market data from disk for the Market Cap tab
            val cached = repo.loadCachedMarkets()
            if (cached) {
                println("Loaded market data from disk cache")
                runOnUiThread { tab2Frag.processGraphs() }
            } else {
                tab2Frag.showStatus("Loading market data…")
            }

            // Step 3: refresh from the network, unless what we have is recent
            if (cached && repo.marketsCacheAgeMs() < MARKETS_FRESH_MS) {
                println("Market cache is fresh, skipping network refresh")
            } else {
                // Retry with backoff so a rate-limited cold start recovers on its own
                var loaded = false
                for (attempt in 1..10) {
                    loaded = repo.refreshMarkets()
                    if (loaded) break
                    println("Failed to load coin list from CoinGecko (attempt $attempt), retrying...")
                    if (!cached) {
                        tab2Frag.showStatus("Couldn't load market data yet. The data provider is busy, retrying…")
                    }
                    kotlinx.coroutines.delay(15_000L * attempt.coerceAtMost(4))
                }
                if (!loaded) {
                    println("Giving up loading the coin list from CoinGecko")
                    if (!cached) {
                        tab2Frag.showStatus("Couldn't load market data. Check your connection, then pull down to retry.")
                    }
                } else {
                    runOnUiThread { tab2Frag.processGraphs() }
                }
            }

            // New coins since the catalog we started with: update the picker in place
            runOnUiThread {
                if (!tab1Frag.initStarted) {
                    refreshTabs()
                } else if (DataSource.data.coins.keys != catalogAtStart) {
                    tab1Frag.refreshCoinList()
                }
            }
            println("Finished initial loading")
        }
    }

    private fun refreshTabs() {
        if (tab1Frag.mainView != null && DataSource.data.coins.isNotEmpty()) {
            tab1Frag.processInit(applicationContext, true)
        }
        tab2Frag.processGraphs()
    }

    companion object {
        // Market data newer than this is shown as-is at launch (pull to refresh still works)
        private const val MARKETS_FRESH_MS = 2 * 60_000L
    }
}
