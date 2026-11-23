package com.backflippedstudios.crypto_ta.frags

import android.Manifest
import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.app.Activity
import android.app.AlertDialog
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Matrix
import android.net.ConnectivityManager
import android.net.Uri
import android.os.AsyncTask
import android.os.Bundle
import android.os.Environment
import com.google.android.material.snackbar.Snackbar
import androidx.core.app.ActivityCompat
import androidx.fragment.app.Fragment
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import androidx.lifecycle.lifecycleScope
import androidx.recyclerview.widget.DividerItemDecoration
import androidx.recyclerview.widget.LinearLayoutManager
import androidx.recyclerview.widget.RecyclerView
import android.util.Log
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.view.animation.OvershootInterpolator
import android.view.inputmethod.InputMethodManager
import android.widget.AdapterView
import android.widget.ImageView
import android.widget.TextView
import com.backflippedstudios.crypto_ta.*
import com.backflippedstudios.crypto_ta.customchartmods.ChartStatusData
import com.backflippedstudios.crypto_ta.data.CryptoRepository
import com.backflippedstudios.crypto_ta.data.DataSource
import com.backflippedstudios.crypto_ta.dropdownmenus.CoinSimpleArrowDropdownAdapter
import com.backflippedstudios.crypto_ta.dropdownmenus.OverlayAdapter
import com.backflippedstudios.crypto_ta.dropdownmenus.SimpleArrowDropdownAdapter
import com.backflippedstudios.crypto_ta.recyclerviews.ChartListAdapter
import com.github.mikephil.charting.charts.CombinedChart
import com.github.mikephil.charting.charts.ScatterChart
import com.github.mikephil.charting.data.CombinedData
import com.github.mikephil.charting.data.Entry as ChartEntry
import com.github.mikephil.charting.data.ScatterData
import com.github.mikephil.charting.data.ScatterDataSet
import com.github.mikephil.charting.interfaces.datasets.IScatterDataSet
import kotlinx.coroutines.GlobalScope
import kotlinx.coroutines.launch
import org.ta4j.core.Tick
import org.threeten.bp.LocalDateTime
import org.threeten.bp.format.DateTimeFormatter
import java.io.File
import java.io.FileOutputStream
import java.lang.Thread.sleep
import java.util.*
import java.util.concurrent.locks.Lock
import java.util.concurrent.locks.ReentrantLock
import kotlin.collections.ArrayList
import kotlin.collections.HashMap
import kotlin.collections.HashSet


class DetailedAnalysisFrag : Fragment() {


    private var PREFS_FILENAME = "com.backflippedstudios.saved.prefs"

    val TIME_PERIOD = "time_period"
    val COIN_SELECTED = "coin_selected"
    val CURRENCY_SELECTED = "currency_selected"
    private val EXCHANGE_SELETED = "exchange_selected"
    val USER_UUID = "user_uuid"
    private var spinnerTimeFirstRun: Boolean = true
    private var spinnerCoinFirstRun: Boolean = true
    private lateinit var layout: View
    val MY_PERMISSIONS_REQUEST_WRITE_FILE = 0
    val MY_PERMISSIONS_REQUEST_READ_FILE = 0
    private val regressionTesting = false

    var mainView: View? = null
    val title = "Detail Analysis"
    private var coinPairItems: ArrayList<String> = ArrayList()


    object data {
        val all_ta = Array<TechnicalAnalysis>(DataSource.Interval.values().size) { TechnicalAnalysis(ArrayList<Tick>()) }
        var taDataLock: Lock = ReentrantLock()
        var mChart: CombinedChart? = null
        var saved_time_period: Int = 0
        var coinSelected: String = "ETH"
        var exchangeSelected: String = "Gdax"
        var currencySelected: String = "USD"
        var runningTA: Lock = ReentrantLock()
        var endTA: Boolean = false
        var prefs: SharedPreferences? = null
        var chartList: java.util.ArrayList<ChartStatusData> = ArrayList()
        lateinit var rvCharts: RecyclerView
        lateinit var rvIndicatorsOverlays: RecyclerView
        var loading = false
        var matrixLocation: Matrix? = null
        var tv_live_price: TextView? = null
        var lastOrientation: Int = Configuration.ORIENTATION_PORTRAIT
        var runningOrientationLoad: Boolean = false
        var isInitialLoadComplete: Boolean = false
        lateinit var ivDrawer: ImageView
        lateinit var ivCollapseArrow: ImageView
        var displayWidth: Int = 0
        var lastMainTouchChart: Overlay.Kind? = null
        var uuid: String = ""
        val systemUIVisibilityPermissions = (View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                or View.SYSTEM_UI_FLAG_IMMERSIVE
//                or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
//                or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                or View.SYSTEM_UI_FLAG_FULLSCREEN
//                or View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                )
        var currentCoinRatio: Float = 0.0F
        var currentUSDValue: Float = 0.0F
        var priceTimer: Timer? = null
        // Candles currently shown on the main chart, for the backtester
        var lastTicks: ArrayList<Tick> = ArrayList()

    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)

        if (data.lastOrientation != newConfig.orientation) {
            data.runningOrientationLoad = true
        }
        data.lastOrientation = newConfig.orientation

    }

    override fun onCreateView(inflater: LayoutInflater, container: ViewGroup?, savedInstanceState: Bundle?): View? {
        //return super.onCreateView(inflater, container, savedInstanceState)
        mainView = inflater.inflate(R.layout.detail_analysis_main_layout, container, false)
        data.endTA = true

        data.lastOrientation = resources.configuration.orientation
        println("_____ON_CREATE______ data.runningOrientationLoad: ${data.runningOrientationLoad}")

        val openPlayStore: Boolean? = activity?.intent?.getStringExtra("openPlayStore")?.toBoolean()
        if (openPlayStore != null && openPlayStore) {
            println("Found open play store")
            try {
                startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=${activity?.packageName}")))
            } catch (anfe: android.content.ActivityNotFoundException) {
                startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=${activity?.packageName}")))
            }
        }



        println("Loading from scratch")
        data.displayWidth = activity?.windowManager?.defaultDisplay?.width!! * 2
        data.loading = true
        activity?.window?.decorView?.systemUiVisibility = data.systemUIVisibilityPermissions
        activity?.window?.addFlags(WindowManager.LayoutParams.FLAG_FULLSCREEN)

        layout = mainView!!.findViewById(R.id.main_frame_layout)

        // targetSdk 35 forces edge-to-edge: keep the chart full-bleed but lift the
        // bottom control bar above the gesture-nav bar and curved screen corners.
        androidx.core.view.ViewCompat.setOnApplyWindowInsetsListener(mainView!!) { _, windowInsets ->
            val bars = windowInsets.getInsets(
                    androidx.core.view.WindowInsetsCompat.Type.systemBars()
                            or androidx.core.view.WindowInsetsCompat.Type.displayCutout())
            mainView?.findViewById<View>(R.id.menu_header_view)?.setPadding(0, 0, 0, bars.bottom)
            windowInsets
        }
        //Get last selected pre-sets
        data.prefs = activity?.getSharedPreferences(PREFS_FILENAME, Context.MODE_PRIVATE)
        data.saved_time_period = data.prefs!!.getInt(TIME_PERIOD, 0)
        data.currencySelected = data.prefs!!.getString(CURRENCY_SELECTED, "USD")!!
        data.coinSelected = data.prefs!!.getString(COIN_SELECTED, "ETH")!!
        data.exchangeSelected = data.prefs!!.getString(EXCHANGE_SELETED, "CoinGecko")!!

        data.uuid = data.prefs!!.getString(USER_UUID, UUID.randomUUID().toString())!!
        mainView?.b_drawer?.setImageResource(R.drawable.menu_red)
        mainView?.b_collapse_arrow?.alpha = 0F
        data.ivDrawer = mainView?.b_drawer!!
        data.ivCollapseArrow = mainView?.b_collapse_arrow!!

        // Always wire the tab up as if online. Being offline at launch used to
        // leave the controls dead (and crashed once a coin list was available);
        // a failed load now shows the retry state and recovers when the
        // network is back, and cached candles are shown when there are any.
        val internetOn = true
        if (internetOn) {
            mainView?.iv_share_screenshot?.setOnClickListener {

                requestWritePermission()

            }
        }
        mainView?.iv_backtest?.setOnClickListener {
            showBacktestDialog()
        }
        mainView?.iv_feedback?.setOnClickListener {
            val bundle = Bundle()
            bundle.putString("uuid", data.uuid)
            Analytics.logEvent("FeebackSelected", bundle)
            val emailIntent = Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:hello@backflippedstudios.com"))
            emailIntent.putExtra(Intent.EXTRA_SUBJECT, "CryptoTA Feedback (v${BuildConfig.VERSION_NAME})")
            try {
                startActivity(Intent.createChooser(emailIntent, "Send feedback"))
            } catch (e: Exception) {
                Snackbar.make(layout, "No email app found", Snackbar.LENGTH_SHORT).show()
            }
        }

        mainView?.swipe_to_refresh_market_cap?.isRefreshing = true
        if (internetOn) {
            //set up spinner_time_period
            val timePeriods = ArrayList<String>(resources.getStringArray(R.array.time_periods).asList())
            val spinnerAdapter = SimpleArrowDropdownAdapter(activity?.applicationContext , R.layout.spinner_dropdown_main_view_with_arrow, timePeriods)
            spinnerAdapter.setDropDownViewResource(R.layout.spinner_dropdown_main_view_no_arrow)
            mainView?.spinner_time_period?.adapter = spinnerAdapter
            mainView?.spinner_time_period?.setSelection(data.saved_time_period)
            mainView?.spinner_time_period?.onItemSelectedListener = object : AdapterView.OnItemSelectedListener {
                override fun onItemSelected(p0: AdapterView<*>?, p1: View?, position: Int, id: Long) {
                    if (spinnerTimeFirstRun) {
                        spinnerTimeFirstRun = false
                        return
                    }


                    //Update shared preferences
                    val editor = data.prefs!!.edit()
                    editor.putInt(TIME_PERIOD, position)
                    editor.apply()

                    if (data.saved_time_period != position) {
                        data.saved_time_period = position
                        data.endTA = true
                        data.runningTA.lock()
                        data.runningTA.unlock()
                        //Update the chart with the latest data from the web
                        println("update graph from period change")
                        updateCurrentGraphFromWebData(position, data.coinSelected, data.exchangeSelected, data.currencySelected, false)
                    }
                }

                override fun onNothingSelected(p0: AdapterView<*>?) = Unit

            }
        }
        if (data.isInitialLoadComplete) {
            processInit(activity!!, internetOn)
        }
        else if(DataSource.data.coins.isNotEmpty()){
            processInit(activity!!, internetOn)
        }

        return mainView
    }

    // "SYM-Name/CUR" entries for every coin in the catalog, sorted
    private fun buildCoinPairList(): ArrayList<String> {
        val validCoins: Map<String, DataSource.Asset> = HashMap(DataSource.data.coins).filter { !it.value.FiatLegalTender }
        val coinPairs: HashSet<String> = HashSet()
        for (coin in validCoins.toSortedMap().iterator()) {
            for (exchange in coin.value.exchanges) {
                if (exchange.paring.contains(coin.value.symbol)) {
                    val name = coin.value.name.replace("/", "_")
                    //if the symbol and name are the same, just print symbol
                    if (coin.value.symbol.toUpperCase() != name.toUpperCase()) {
                        coinPairs.add(exchange.paring.toUpperCase().replaceFirst(coin.value.symbol.toUpperCase(),
                                coin.value.symbol.toUpperCase() + "-" + name.capitalize() + "/"))
                    } else {
                        coinPairs.add(exchange.paring.replace(coin.value.symbol, coin.value.symbol + "/").toUpperCase())
                    }
                }
            }
        }
        val list = ArrayList(coinPairs)
        list.sort()
        return list
    }

    private fun indexOfSelectedPair(pairs: List<String>): Int =
            pairs.indexOfFirst {
                val coinSelect = it.substringBefore("/").substringBefore("-")
                coinSelect.contentEquals(data.coinSelected) && it.substringAfter("/").contentEquals(data.currencySelected)
            }

    /**
     * Swaps in the latest coin list without reloading the chart. Used when the
     * catalog changes after the tab is already showing (e.g. the bundled
     * snapshot was replaced by fresh data). The selection stays on the current
     * pair, which the spinner listener treats as "no change".
     */
    fun refreshCoinList() {
        val view = mainView ?: return
        val ctx = activity ?: return
        if (!initStarted) return
        val pairs = buildCoinPairList()
        val index = indexOfSelectedPair(pairs)
        if (pairs.isEmpty() || index < 0 || pairs == coinPairItems) return
        val coinAdapter = CoinSimpleArrowDropdownAdapter(ctx, R.layout.spinner_dropdown_main_view_with_arrow, pairs)
        coinAdapter.setDropDownViewResource(R.layout.spinner_dropdown_main_view_no_arrow)
        view.spinner_coin_type.adapter = coinAdapter
        view.spinner_coin_type.setSelection(index)
        coinPairItems = pairs
    }

    @Volatile
    var initStarted = false

    fun processInit(context: Context,internetOn: Boolean) {
        initStarted = true
        val strListCoins: ArrayList<String> = ArrayList()
        //Dropdown for coins
        var strListCoins1 = strListCoins
        if (internetOn) {

            strListCoins1 = buildCoinPairList()


            val coinAdapter = CoinSimpleArrowDropdownAdapter(context, R.layout.spinner_dropdown_main_view_with_arrow, strListCoins1)
            coinAdapter.setDropDownViewResource(R.layout.spinner_dropdown_main_view_no_arrow)

            //Get index for selected coin
            val coinIndex: Int = strListCoins1

                    .firstOrNull {
                        var coinSelect = it.substringBefore("/")
                        if (coinSelect.contains("-")) {
                            coinSelect = coinSelect.substringBefore("-")
                        }
                        val currencySelect = it.substringAfter("/")
                        //                                println("$coinSelect == ${data.coinSelected}; $currencySelect == ${data.currencySelected}")
                        coinSelect.contentEquals(data.coinSelected) && currencySelect.contentEquals(data.currencySelected)
                    }
                    ?.let { strListCoins1.indexOf(it) }
                    ?: 0
            mainView?.spinner_coin_type?.adapter = coinAdapter
            mainView?.spinner_coin_type?.setSelection(coinIndex)
            coinPairItems = strListCoins1
            // 250 coins x 3 pairs is too long to scroll: tapping the spinner opens
            // a filterable search dialog instead of the stock popup.
            mainView?.spinner_coin_type?.setOnTouchListener { _, event ->
                if (event.action == android.view.MotionEvent.ACTION_UP) {
                    showCoinSearchDialog()
                }
                true
            }
            mainView?.spinner_coin_type?.onItemSelectedListener = object : AdapterView.OnItemSelectedListener {
                override fun onItemSelected(p0: AdapterView<*>?, p1: View?, position: Int, id: Long) {
                    if (spinnerCoinFirstRun) {
                        spinnerCoinFirstRun = false
                        return
                    }
                    //Update shared preferences
                    val editor = data.prefs!!.edit()
                    val coinPair = p1?.findViewById<TextView>(R.id.tvHeader)?.text as String?

                    //Remove first coin description
                    //                            val dashIndex = coinPair?.indexOf("-")
                    //                            val slashIndex = coinPair?.indexOf("/")
                    //                            if(dashIndex!! > 0) {
                    //                                coinPair = coinPair?.removeRange(dashIndex!!, slashIndex!!)
                    //                            }
                    //Get the selected coin and currency
                    var selectedCoin = coinPair?.substringBefore("/")!!
                    if (selectedCoin.contains("-")) {
                        selectedCoin = selectedCoin.substringBefore("-")
                    }
                    val selectedCurrency = coinPair.substringAfter("/")
                    editor.putString(COIN_SELECTED, selectedCoin)
                    editor.putString(CURRENCY_SELECTED, selectedCurrency)
                    editor.apply()
                    val bundle = Bundle()
                    bundle.putString("uuid", data.uuid)
                    bundle.putString("base_coin", selectedCoin)
                    bundle.putString("currency", selectedCurrency)
                    Analytics.logEvent("changing_coin", bundle)

                    if (data.coinSelected != selectedCoin || data.currencySelected != selectedCurrency) {

                        var len = resources.getStringArray(R.array.time_periods).size - 1
                        println("Clearing all TA 0..$len")
                        for (i in 0..len) {
                            data.all_ta[i].clearAll()
                        }
                        data.coinSelected = selectedCoin
                        data.currencySelected = selectedCurrency
                        //                        data.dataSource.initExchangesForCoin(data.coinSelected.toLowerCase())
                        updateDataSourceLabel()
                        //                        updateCurrencyList()
                        //                println("update graph from coin change")
                        //Update the chart with the latest data from the web
                        println("Trying lock")
                        data.endTA = true
                        data.runningTA.lock()
                        data.runningTA.unlock()
                        println("Time to end ta: ${data.endTA}")
                        updateCurrentGraphFromWebData(data.saved_time_period, data.coinSelected, data.exchangeSelected, data.currencySelected, true && !data.isInitialLoadComplete)

                    }


                }

                override fun onNothingSelected(p0: AdapterView<*>?) = Unit

            }
        }
        //Live price
        if (internetOn) {

            //Initial value of live price, fetched off the main thread
            updateCurrentPrices()

            //Stream live prices over the Coinbase WebSocket feed when the pair
            //exists there; the polling timer below stays as the fallback.
            com.backflippedstudios.crypto_ta.data.LivePriceFeed.onPrice = { product, price ->
                if (product == "${data.coinSelected.toUpperCase()}-${data.currencySelected.toUpperCase()}") {
                    onStreamedPrice(price)
                }
            }
            com.backflippedstudios.crypto_ta.data.LivePriceFeed.subscribe(
                    "${data.coinSelected.toUpperCase()}-${data.currencySelected.toUpperCase()}")

            //Create task to periodically refresh the live price. CoinGecko's free
            //tier is rate limited, so poll gently and never stack timers.
            data.priceTimer?.cancel()
            val timer = Timer()
            data.priceTimer = timer
            timer.schedule(object : TimerTask() {
                override fun run() {
                    // The WebSocket feed already covers both price fields for USD pairs
                    if (com.backflippedstudios.crypto_ta.data.LivePriceFeed.isStreaming
                            && data.currencySelected.contains("USD")) {
                        return
                    }
                    try {
                        val newPrice = MainActivity.data.dataSource.getCurrentValue(data.coinSelected,
                                data.exchangeSelected,
                                data.currencySelected)
                        newPrice.toString().replace(",", ".").toFloat()
                        var newUSDPrice = MainActivity.data.dataSource.getUSDValue(
                                data.coinSelected,
                                data.exchangeSelected)
                        newUSDPrice.toString().replace(",", ".").toFloat()

                        var color: Int = ContextCompat.getColor(activity?.applicationContext!!, R.color.md_white_1000)
                        val oldPrice: Float = data.currentCoinRatio
                        if (oldPrice == newPrice) {
                            color = ContextCompat.getColor(activity?.applicationContext!!, R.color.md_white_1000)
                        } else if (oldPrice > newPrice) {
                            color = ContextCompat.getColor(activity?.applicationContext!!, R.color.md_red_500)
                        } else if (oldPrice < newPrice) {
                            color = ContextCompat.getColor(activity?.applicationContext!!, R.color.md_green_500)
                        }


                        activity?.runOnUiThread {
                            try {
                                mainView?.tv_live_price?.setTextColor(color)
                                mainView?.tv_usd_value?.setTextColor(color)

                                var coinPair = data.coinSelected + "/" + data.currencySelected + " "

                                var diff = (newPrice - oldPrice).toString()

                                diff = formatDiff(newPrice - oldPrice, newPrice)
                                mainView?.tv_live_price?.text = coinPair + formatPrice(newPrice) +
                                        "(" + (diff) + ")"

                                if (newUSDPrice > 1) {
                                    newUSDPrice = "%.2f".format(newUSDPrice).toFloat()
                                } else {
                                    newUSDPrice = "%.4f".format(newUSDPrice).toFloat()
                                }
                                diff = (newUSDPrice - data.currentUSDValue).toString()
                                diff.replace(",", ".")
                                diff = "%.4f".format(diff.toFloat())
                                if (!data.currencySelected.contains("USD")) {
                                    mainView?.tv_usd_value?.text = data.coinSelected + "/USD $" + formatPrice(newUSDPrice) +
                                            "(" + diff + ")"
                                    showUsdLine(true)
                                } else {
                                    // Already a USD pair: the second line would only repeat the first
                                    showUsdLine(false)
                                }

                                data.currentCoinRatio = newPrice
                                data.currentUSDValue = newUSDPrice
                            } catch (e: Exception) {
                            }

                        }
                    } catch (e: Exception) {
                    }
                }
            }, 0, 20000) //refresh the live price every 20s

            //Add list for Overlay Adapter
            val list = ArrayList<Overlay>()
            val allList = HashMap<Overlay.Kind, Overlay>()
            for (item in Overlay.Kind.values()) {
                //println("item " + item.name)
                var overlay = Overlay(activity?.applicationContext!!, item)
                if (overlay.kindData.visible) {
                    list.add(overlay)
                }
                allList[item] = overlay
            }
            //Init dropdown overlays

            mainView?.indicators_recycler_view?.adapter = OverlayAdapter(activity as Context, list, allList)
            mainView?.indicators_recycler_view?.layoutManager = LinearLayoutManager(activity, LinearLayoutManager.VERTICAL, false)
            mainView?.indicators_recycler_view?.setHasFixedSize(true)
            data.rvIndicatorsOverlays = mainView?.indicators_recycler_view!!
            data.rvIndicatorsOverlays.addItemDecoration(DividerItemDecoration(activity, LinearLayoutManager.VERTICAL))

            //Set the initial style for the chart
            if (data.chartList.isEmpty()) {
                data.chartList.add(data.chartList.size, ChartStatusData(ChartStatusData.Status.LOADING, ChartStatusData.Type.MAIN_CHART, Overlay.Kind.None))
                for (overlay in OverlayAdapter.data.list) {
                    if (overlay.separateChart and overlay.selected) {
                        data.chartList.add(data.chartList.size, ChartStatusData(ChartStatusData.Status.LOADING, ChartStatusData.Type.SEPARATE_CHART, overlay.kind))
                    }
                }
            } else {
                updateChartStatus(ChartStatusData.Status.LOADING, ChartStatusData.Type.MAIN_CHART, Overlay.Kind.None)
                for (overlay in OverlayAdapter.data.list) {
                    if (overlay.separateChart and overlay.selected) {
                        updateChartStatus(ChartStatusData.Status.LOADING, ChartStatusData.Type.SEPARATE_CHART, overlay.kind)
                    }
                }
            }
        }


        //Internet not on
        if (!internetOn) {
            if (data.chartList.isEmpty()) {
                data.chartList.add(ChartStatusData(ChartStatusData.Status.INTERNET_OUT, ChartStatusData.Type.MAIN_CHART, Overlay.Kind.None))
            }
        }

        mainView?.all_charts_recycler_view?.adapter = ChartListAdapter(activity as Context, data.chartList)
        mainView?.all_charts_recycler_view?.layoutManager = LinearLayoutManager(activity)
        (mainView?.all_charts_recycler_view?.adapter as ChartListAdapter).notifyDataSetChanged()
        //                all_charts_recycler_view.addItemDecoration(RecyclerViewMargin(activity))
        mainView?.all_charts_recycler_view?.setOnClickListener {
            if (mainView?.indicators_recycler_view?.visibility == View.VISIBLE) {
                hideIndicatorsList()
            }
        }

        data.rvCharts = mainView?.all_charts_recycler_view!!

        //On swipe down, refresh overlays
        if (internetOn) {
            mainView?.swipe_to_refresh_market_cap?.setOnRefreshListener {
                println("Updating Graph")
                if (!data.loading) {
                    data.endTA = true
                    data.runningTA.lock()
                    data.runningTA.unlock()
                    updateCurrentGraphFromWebData(data.saved_time_period, data.coinSelected, data.exchangeSelected, data.currencySelected, true)
                }
            }
        }

        mainView?.b_drawer?.setOnClickListener {
            if (mainView?.indicators_recycler_view?.visibility == View.VISIBLE) {
                hideIndicatorsList()
            } else {
                displayIndicatorList()
            }

        }

        mainView?.b_collapse_arrow?.setOnClickListener {
            hideIndicatorsList()
        }

        mainView?.b_drawer?.isClickable = false

        //Updating overlays
        if (internetOn) {
            mainView?.swipe_to_refresh_market_cap?.isRefreshing = true

            data.rvIndicatorsOverlays.setBackgroundColor(ContextCompat.getColor(activity?.applicationContext!!, R.color.md_grey_700))
            data.rvIndicatorsOverlays.alpha = 0F
            data.rvIndicatorsOverlays.setHasFixedSize(true)

            data.rvIndicatorsOverlays.isDrawingCacheEnabled = true
            data.rvIndicatorsOverlays.drawingCacheQuality = View.DRAWING_CACHE_QUALITY_HIGH
            data.rvIndicatorsOverlays.layoutParams.height = 550

            //Update the initial graph
            data.loading = false
            println("Finished loading: ${data.loading}")

            if (!regressionTesting) {
                updateCurrentGraphFromWebData(data.saved_time_period, data.coinSelected, data.exchangeSelected, data.currencySelected, false)
            }


        }

        data.runningOrientationLoad = false
        data.isInitialLoadComplete = true

        if (regressionTesting && internetOn) {
            GlobalScope.launch {
                for (pair in strListCoins1) {

                    var selectedCoin = pair.substringBefore("/")
                    if (selectedCoin.contains("-")) {
                        selectedCoin = selectedCoin.substringBefore("-")
                    }
                    val selectedCurrency = pair.substringAfter("/")
                    data.coinSelected = selectedCoin
                    data.currencySelected = selectedCurrency

                    val coinIndex: Int = strListCoins1

                            .firstOrNull {
                                var coinSelect = it.substringBefore("/")
                                if (coinSelect.contains("-")) {
                                    coinSelect = coinSelect.substringBefore("-")
                                }
                                var currencySelect = it.substringAfter("/")
                                //                                println("$coinSelect == ${data.coinSelected}; $currencySelect == ${data.currencySelected}")
                                coinSelect.contentEquals(data.coinSelected) && currencySelect.contentEquals(data.currencySelected)
                            }
                            ?.let { strListCoins1.indexOf(it) }
                            ?: 0
                    activity?.runOnUiThread {
                        mainView?.spinner_coin_type?.setSelection(coinIndex)
                    }
                    updateDataSourceLabel()
                    executeGraphUpdate(data.saved_time_period, selectedCoin, data.exchangeSelected, selectedCurrency, true, true)

                    var loadingComplete = false
                    while (!loadingComplete) {
                        loadingComplete = ChartListAdapter.data.status == ChartStatusData.Status.LOADING_COMPLETE
                        sleep(20)
                    }

                }
            }
        }
        hideIndicatorsList()
    }

    private fun getNavigationBarHeight(context: Context, orientation: Int): Int {
        val resources = context.resources

        val id = resources.getIdentifier(
                if (orientation == Configuration.ORIENTATION_PORTRAIT) "navigation_bar_height" else "navigation_bar_height_landscape",
                "dimen", "android")
        return if (id > 0) {
            resources.getDimensionPixelSize(id)
        } else 0
    }

    private fun createScreenshotAndSendImage(it: View, resizeForVertical: Boolean) {
        val bundle = Bundle()
        bundle.putString("uuid", data.uuid)
        bundle.putString("CoinPair", data.coinSelected + "/" + data.currencySelected)
        Analytics.logEvent("SavingScreenshot", bundle)
        var bitmap = screenShot(it.rootView)
//        println("Before Bitmap size: h ${bitmap.height} w ${bitmap.width}")

        if (resizeForVertical) {
            val aspectRatio: Double = bitmap.width.toDouble() / bitmap.height.toDouble()
            // 1080×1350
            val adjustedHeight = 1350
            val adjustedWidth = Math.round((adjustedHeight * aspectRatio)).toInt()
//            println("Aspect ratio: $aspectRatio width: $adjustedWidth")
            val scalledBitmap = Bitmap.createScaledBitmap(bitmap, adjustedWidth, adjustedHeight, false)
            bitmap = Bitmap.createBitmap(1080, 1350, Bitmap.Config.ARGB_8888)
            val diffOnWidth = 1080 - adjustedWidth
            val offsetToCenterImage = (diffOnWidth / 2).toFloat()
            val comboImage = Canvas(bitmap)
            comboImage.drawBitmap(scalledBitmap, offsetToCenterImage, 0F, null)
        }

//        println("After Bitmap size: h ${bitmap.height} w ${bitmap.width}")

        val current = LocalDateTime.now()

        val formatter = DateTimeFormatter.ofPattern("yyyy_MM_dd__HH_mm_ss")
        val formatted = current.format(formatter)
        val file = saveBitmap(bitmap, "CryptoTA_$formatted.png")
//        println("File saved: " + file.absolutePath)
        //            val uri = Uri.fromFile(File(file.absolutePath))
        val apkURI = FileProvider.getUriForFile(activity?.applicationContext!!,
                activity?.applicationContext!!.applicationContext.packageName + ".provider", file)

        var shareIntent = Intent()
        shareIntent.action = Intent.ACTION_SEND
        shareIntent.putExtra(Intent.EXTRA_STREAM, apkURI)
        shareIntent.type = "image/*"
        shareIntent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        startActivity(Intent.createChooser(shareIntent, "share via"))
    }

    private fun saveBitmap(bitmap: Bitmap, fileName: String): File {
        val path: String = activity?.getExternalFilesDir(null)?.absolutePath ?: activity?.filesDir!!.absolutePath
        val dir = File(path)
        if (!dir.exists()) {
            dir.mkdirs()
        }
        val file = File(dir, fileName)
        try {
            var fOut = FileOutputStream(file)
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, fOut)
            fOut.flush()
            fOut.close()
        } catch (e: Exception) {
            e.printStackTrace()
        }
        return file
    }

    private fun screenShot(view: View): Bitmap {
        val heigth = getNavigationBarHeight(activity?.applicationContext!!, activity?.applicationContext!!.resources.configuration.orientation)
        lateinit var bitmap: Bitmap
        if (activity?.applicationContext!!.resources.configuration.orientation == Configuration.ORIENTATION_PORTRAIT) {
            bitmap = Bitmap.createBitmap(view.width, view.height - heigth, Bitmap.Config.ARGB_8888)
        } else {
            bitmap = Bitmap.createBitmap(view.width - heigth, view.height, Bitmap.Config.ARGB_8888)
        }
        val canvas = Canvas(bitmap)
        view.draw(canvas)
        return bitmap
    }

    private fun requestWritePermission() {
        // API 29+ writes to app-specific storage, which needs no permission.
        if (android.os.Build.VERSION.SDK_INT >= 29) {
            requestImageResize()
            return
        }
        // Permission has not been granted and must be requested.

        if (ActivityCompat.checkSelfPermission(activity?.applicationContext!!,
                        Manifest.permission.WRITE_EXTERNAL_STORAGE)
                != PackageManager.PERMISSION_GRANTED) {

            // Permission is not granted
            // Should we show an explanation?
            if (shouldShowRequestPermissionRationale(
                            Manifest.permission.WRITE_EXTERNAL_STORAGE)) {
                // Show an explanation to the user *asynchronously* -- don't block
                // this thread waiting for the user's response! After the user
                // sees the explanation, try again to request the permission.
                val snackbar = Snackbar.make(layout,
                        "Requesting write permissions",
                        Snackbar.LENGTH_INDEFINITE)
                snackbar.setAction("Requesting permissions to write screenshot " +
                        "to device to be able to share screenshot") {
                    requestPermissions(
                            arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE),
                            MY_PERMISSIONS_REQUEST_WRITE_FILE)
                }
            } else {
                // No explanation needed, we can request the permission.
                requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE),
                        MY_PERMISSIONS_REQUEST_WRITE_FILE)
            }
        } else {
            requestImageResize()
        }
    }

    private fun requestImageResize() {
        if (activity?.resources?.configuration?.orientation == Configuration.ORIENTATION_PORTRAIT) {
            val alertDialogBuilder = AlertDialog.Builder(activity)
            alertDialogBuilder.setTitle("Resize Image")
            alertDialogBuilder.setMessage("Would you like to resize image for Instagram?")
            alertDialogBuilder.setPositiveButton("Yes") { dialogInterface, i ->
                createScreenshotAndSendImage(activity?.window?.decorView?.rootView!!, true)
            }
            alertDialogBuilder.setNegativeButton("No") { dialogInterface, i ->
                createScreenshotAndSendImage(activity?.window?.decorView?.rootView!!, false)
            }
            val dialog: AlertDialog = alertDialogBuilder.create()
            dialog.show()
            dialog.getButton(AlertDialog.BUTTON_NEGATIVE).setTextColor(ContextCompat.getColor(activity?.applicationContext!!, R.color.md_black_1000))
            dialog.getButton(AlertDialog.BUTTON_POSITIVE).setTextColor(ContextCompat.getColor(activity?.applicationContext!!, R.color.md_black_1000))
        } else {
            createScreenshotAndSendImage(activity?.window?.decorView?.rootView!!, false)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int,
                                            permissions: Array<String>, grantResults: IntArray) {
        when (requestCode) {
            MY_PERMISSIONS_REQUEST_WRITE_FILE -> {
                // If request is cancelled, the result arrays are empty.
                if ((grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED)) {
                    // permission was granted, yay! Do the
                    // contacts-related task you need to do.
                    Snackbar.make(layout,
                            "Permission granted",
                            Snackbar.LENGTH_SHORT).show()

                    requestImageResize()
                } else {
                    // permission denied, boo! Disable the
                    // functionality that depends on this permission.
                    Snackbar.make(layout,
                            "Permission denied",
                            Snackbar.LENGTH_SHORT).show()
                }
                return
            }

            // Add other 'when' lines to check for other
            // permissions this app might request.
            else -> {
                // Ignore all other requests.
            }
        }
    }

    fun updateChartStatus(status: ChartStatusData.Status, type: ChartStatusData.Type, kind: Overlay.Kind = Overlay.Kind.None) {
        for (chart in data.chartList) {

            if (type == ChartStatusData.Type.MAIN_CHART && chart.type == type){
                chart.status = status
                chart.kind = kind
            }
            else if (chart.type == type && chart.kind == kind) {
                chart.status = status
            }
        }
    }

    // Fetches on IO, posts to the UI thread — safe to call from anywhere
    private fun updateCurrentPrices() {
        val lifecycle = view?.let { viewLifecycleOwner.lifecycleScope } ?: return
        lifecycle.launch {
            try {
                val newPrice = CryptoRepository.getCurrentValue(data.coinSelected,
                        data.exchangeSelected,
                        data.currencySelected)
                val newUSDPrice = CryptoRepository.getUSDValue(
                        data.coinSelected,
                        data.exchangeSelected)

                val ctx = activity?.applicationContext ?: return@launch
                mainView?.tv_live_price?.setTextColor(ContextCompat.getColor(ctx, R.color.md_white_1000))
                mainView?.tv_usd_value?.setTextColor(ContextCompat.getColor(ctx, R.color.md_white_1000))

                // No price yet (offline / rate limited): show a dash, not "0"
                mainView?.tv_live_price?.text = data.coinSelected + "/" + data.currencySelected +
                        " " + (if (newPrice > 0f) formatPrice(newPrice) else "—")
                if (data.currencySelected.contains("USD")) {
                    showUsdLine(false)
                } else {
                    mainView?.tv_usd_value?.text = data.coinSelected + "/USD $" + formatPrice(newUSDPrice)
                    showUsdLine(true)
                }
            } catch (e: Exception) {

            }
        }
    }

    private fun displayIndicatorList() {

        mainView?.b_drawer?.animate()
                ?.rotation(90F)
                ?.alpha(0F)
                ?.duration = 200
        mainView?.b_collapse_arrow?.animate()
                ?.rotation(540F)
                ?.alpha(1F)
                ?.duration = 200


        data.rvIndicatorsOverlays.visibility = View.VISIBLE
        val x = activity?.windowManager?.defaultDisplay?.width!! - data.rvIndicatorsOverlays.width
        data.rvIndicatorsOverlays.animate()
                .alpha(1.0F)
                .translationX(x.toFloat())
                .setDuration(500)
                .setInterpolator(OvershootInterpolator())
                .setListener(object : AnimatorListenerAdapter() {
                    override fun onAnimationEnd(animation: Animator) {
                        super.onAnimationEnd(animation)
                        data.rvIndicatorsOverlays.visibility = View.VISIBLE
                    }
                }
                )
    }

    private fun hideIndicatorsList() {

        mainView?.let {
            mainView?.b_drawer?.animate()
                    ?.rotation(0F)
                    ?.alpha(1F)
                    ?.duration = 200
            mainView?.b_collapse_arrow?.animate()
                    ?.rotation(0F)
                    ?.alpha(0F)
                    ?.duration = 200
        }



        data.displayWidth = activity?.windowManager?.defaultDisplay?.width!! * 2
        data.rvIndicatorsOverlays.animate()
                .alpha(0.0F)
                .translationX(data.displayWidth.toFloat())
                .setDuration(500)
                .setInterpolator(OvershootInterpolator())
                .setListener(object : AnimatorListenerAdapter() {
                    override fun onAnimationEnd(animation: Animator) {
                        super.onAnimationEnd(animation)
                        data.rvIndicatorsOverlays.visibility = View.GONE
                    }
                }
                )
        val imm = activity?.getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
        if (activity?.currentFocus != null)
            imm.hideSoftInputFromWindow(activity?.currentFocus?.windowToken, 0)
    }

    private fun updateIndicatorTitle(runningTA: Boolean) {
        if (runningTA) {
            println("TA Running, making title Loading")
            hideIndicatorsList()
            mainView?.let {
                mainView?.b_drawer?.setImageResource(R.drawable.menu_yellow)
                mainView?.b_drawer?.isClickable = false
            }

        } else {
            println("TA not running, making  title Indicators")
            mainView?.b_drawer?.setImageResource(R.drawable.menu_white)
            mainView?.b_drawer?.isClickable = true
        }
    }

    // Data source is chosen automatically (Coinbase when the pair exists, else
    // CoinGecko); this just keeps the label in the bottom bar accurate.
    fun updateDataSourceLabel() {
        activity?.runOnUiThread {
            mainView?.tv_data_source?.text = DataSource.lastCandleSource
        }
    }

    private fun updateCurrentGraphFromWebData(position: Int, coin: String, exchange: String, currency: String, forceUpdate: Boolean) {
        println("Attempting  to update graph, Pos:$position, Coin:$coin, exchange:$exchange, Currency:$currency, forceUpdate:$forceUpdate")

        GlobalScope.launch(kotlinx.coroutines.Dispatchers.IO) {
            executeGraphUpdate(position, coin, exchange, currency, forceUpdate)
        }
    }

    // Automatic retries after a failed chart load, counted per coin/period so
    // switching charts starts with a full budget
    private var failedLoadRetries = 0
    private var failedLoadKey = ""
    private val MAX_FAILED_LOAD_RETRIES = 3

    private suspend fun executeGraphUpdate(
            position: Int,
            coin: String,
            exchange: String,
            currency: String,
            forceUpdate: Boolean,
            runTA: Boolean = true
    ) {
        activity?.runOnUiThread {
            mainView?.swipe_to_refresh_market_cap?.isRefreshing = true
            updateCurrentPrices()
        }
        println("Task running")
        activity?.runOnUiThread {
            mainView?.spinner_coin_type?.isEnabled = false
            mainView?.spinner_time_period?.isEnabled = false
        }
        if (data.all_ta[position].getCandlestickData(Overlay.Kind.CandleStick).size == 0 || forceUpdate) {
            updateChartStatus(ChartStatusData.Status.LOADING, ChartStatusData.Type.MAIN_CHART, Overlay.Kind.None)
            //                    data.chartList[0] = ChartStatusData(ChartStatusData.Status.LOADING,ChartStatusData.Type.MAIN_CHART)
            for (overlay in OverlayAdapter.data.list) {
                if (overlay.separateChart and overlay.selected) {
                    updateChartStatus(ChartStatusData.Status.LOADING, ChartStatusData.Type.SEPARATE_CHART, overlay.kind)
                }
            }
            activity?.runOnUiThread {
                if (mainView?.all_charts_recycler_view?.adapter != null)
                    mainView?.all_charts_recycler_view?.adapter!!.notifyDataSetChanged()

                //Reset legends
                for ((key, chart) in ChartListAdapter.data.charts) {
                    chart as CombinedChart
                    chart.xAxis.limitLines.removeAll(chart.xAxis.limitLines)
                    chart.legend.resetCustom()
                }
            }


            val interval = DataSource.Interval.values()[position]
            println("Getting data from web")
            com.backflippedstudios.crypto_ta.data.LivePriceFeed.subscribe(
                    "${coin.toUpperCase()}-${currency.toUpperCase()}")
            val ticks = CryptoRepository.getCandles(coin, exchange, currency, interval)
            data.lastTicks = ticks
            updateDataSourceLabel()
            Log.d("DEBUG", "Finished getting data")
            if (ticks.size < 10) {
                val loadKey = "$coin/$currency/$position"
                if (loadKey != failedLoadKey) {
                    failedLoadKey = loadKey
                    failedLoadRetries = 0
                }
                val willRetry = failedLoadRetries < MAX_FAILED_LOAD_RETRIES
                ChartListAdapter.data.failedText =
                        if (willRetry) "Couldn't load chart data. Retrying in a moment…"
                        else "Couldn't load chart data. Pull down to retry."
                activity?.runOnUiThread {
                    updateChartStatus(ChartStatusData.Status.UPDATE_FAILED, ChartStatusData.Type.MAIN_CHART)
                    for (overlay in OverlayAdapter.data.list) {
                        if (overlay.separateChart and overlay.selected) {
                            updateChartStatus(ChartStatusData.Status.UPDATE_FAILED, ChartStatusData.Type.SEPARATE_CHART, overlay.kind)
                        }
                    }
                    if (mainView?.all_charts_recycler_view?.adapter != null)
                        mainView?.all_charts_recycler_view?.adapter!!.notifyDataSetChanged()

                    mainView?.b_drawer?.setImageResource(R.drawable.menu_red)
                    mainView?.b_drawer?.isClickable = false
                    mainView?.tv_data_source?.text = "No data"

                    mainView?.swipe_to_refresh_market_cap?.isRefreshing = false
                    mainView?.spinner_coin_type?.isEnabled = true
                    mainView?.spinner_time_period?.isEnabled = true
                }

                // Usually a rate limit: try again by ourselves a couple of times,
                // as long as the user is still looking at the same chart
                // (CoinGecko's limit resets within about a minute: wait 20s, 40s, 60s)
                if (willRetry) {
                    failedLoadRetries++
                    val attempt = failedLoadRetries
                    kotlinx.coroutines.delay(20_000L * attempt)
                    if (failedLoadKey == loadKey && failedLoadRetries == attempt
                            && coin == data.coinSelected && currency == data.currencySelected
                            && position == data.saved_time_period
                            && data.lastTicks.size < 10) {
                        println("Retrying failed chart load ($attempt/$MAX_FAILED_LOAD_RETRIES)")
                        executeGraphUpdate(position, coin, exchange, currency, true, runTA)
                    }
                }

                return
            } else {
                failedLoadRetries = 0
                failedLoadKey = ""
                println("Doing TA $position")
                DetailedAnalysisFrag.data.taDataLock.lock()
                data.all_ta[position].clearAll()
                data.all_ta[position].updateCandlestickData(ticks, addTimeSeriesData = true)
                DetailedAnalysisFrag.data.taDataLock.unlock()


                updateChartStatus(ChartStatusData.Status.UPDATE_CANDLESTICKS, ChartStatusData.Type.MAIN_CHART, Overlay.Kind.None)
                for (overlay in OverlayAdapter.data.list) {
                    if (overlay.separateChart and overlay.selected) {
                        updateChartStatus(ChartStatusData.Status.INITIAL_LOAD, ChartStatusData.Type.SEPARATE_CHART, overlay.kind)
                    }
                }
                if (mainView?.all_charts_recycler_view?.adapter != null)
                    activity?.runOnUiThread {
                        mainView?.all_charts_recycler_view?.adapter!!.notifyDataSetChanged()
                    }
                activity?.runOnUiThread {
                    //Reset legends
                    for ((key, chart) in ChartListAdapter.data.charts) {
                        chart as CombinedChart
                        chart.xAxis.limitLines.removeAll(chart.xAxis.limitLines)
                        chart.legend.resetCustom()
                    }
                }

                //Disabling because it looks redundant
                activity?.runOnUiThread { updateIndicatorTitle(runTA) }
                if (runTA) {
                    data.endTA = false
                    data.runningTA.lock()
                    data.all_ta[position] = TechnicalAnalysis(ticks,
                            TechnicalAnalysis.TAData(data.all_ta[position].getCandlestickData(Overlay.Kind.CandleStick),
                                    Overlay.Kind.CandleStick))
                    data.endTA = false
                    data.runningTA.unlock()

                    println("TA Finished")
                    activity?.runOnUiThread {
                        data.endTA = false
                        updateIndicatorTitle(false)
                    }
                }
            }
        }else {
            activity?.runOnUiThread {
                println("TA Done, time to update recycler")
                updateIndicatorTitle(false)
            }
        }

        GlobalScope.launch {
            data.endTA = false
            data.runningTA.lock()
            data.all_ta[position].updateNonSelectedItems()
            data.endTA = false
            data.runningTA.unlock()
        }

        println("{updatedGraph} Chart list size: " + data.chartList.size)
        updateChartStatus(ChartStatusData.Status.UPDATE_OVERLAYS, ChartStatusData.Type.MAIN_CHART)

        for (overlay in OverlayAdapter.data.list) {
            if (overlay.separateChart and overlay.selected) {
                updateChartStatus(ChartStatusData.Status.TOGGLE_CHART, ChartStatusData.Type.SEPARATE_CHART, overlay.kind)
            }
        }

        activity?.runOnUiThread {
            if (mainView?.all_charts_recycler_view?.adapter != null)
                mainView?.all_charts_recycler_view?.adapter!!.notifyDataSetChanged()

            mainView?.spinner_coin_type?.isEnabled = true
            mainView?.spinner_time_period?.isEnabled = true
            mainView?.swipe_to_refresh_market_cap?.isRefreshing = false
        }

    }

    // Applies a streamed Coinbase tick to the price displays
    private fun onStreamedPrice(newPrice: Float) {
        activity?.runOnUiThread {
            try {
                val ctx = activity?.applicationContext ?: return@runOnUiThread
                val oldPrice = data.currentCoinRatio
                val color = when {
                    oldPrice < newPrice -> ContextCompat.getColor(ctx, R.color.md_green_500)
                    oldPrice > newPrice -> ContextCompat.getColor(ctx, R.color.md_red_500)
                    else -> ContextCompat.getColor(ctx, R.color.md_white_1000)
                }
                mainView?.tv_live_price?.setTextColor(color)
                val diff = formatDiff(newPrice - oldPrice, newPrice)
                mainView?.tv_live_price?.text = data.coinSelected + "/" + data.currencySelected +
                        " " + formatPrice(newPrice) + "(" + diff + ")"
                if (data.currencySelected.contains("USD")) {
                    showUsdLine(false)
                }
                data.currentCoinRatio = newPrice
            } catch (e: Exception) {
            }
        }
    }

    // ---- Strategy backtesting (ta4j strategy engine) ----

    // Runs every preset against the current chart and shows a ranked scoreboard
    private fun showBacktestDialog() {
        val lifecycle = view?.let { viewLifecycleOwner.lifecycleScope } ?: return
        lifecycle.launch {
            val ticks = if (data.lastTicks.isNotEmpty()) data.lastTicks
            else CryptoRepository.getCandles(data.coinSelected, data.exchangeSelected,
                    data.currencySelected, DataSource.Interval.values()[data.saved_time_period])

            val results = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Default) {
                Backtester.runAll(ticks)
            }
            val ctx = activity ?: return@launch
            if (results.isEmpty()) {
                android.widget.Toast.makeText(ctx,
                        "Not enough chart data to backtest", android.widget.Toast.LENGTH_SHORT).show()
                return@launch
            }

            val buyHold = results[0].buyHoldPercent
            val labels = results.mapIndexed { i, r ->
                val trophy = if (i == 0 && r.profitPercent > 0) "🏆 " else ""
                "$trophy${r.presetName}   ${"%+.2f%%".format(r.profitPercent)}  (${r.tradeCount} trades)"
            }.toTypedArray()

            AlertDialog.Builder(ctx, AlertDialog.THEME_DEVICE_DEFAULT_DARK)
                    .setTitle("${data.coinSelected}/${data.currencySelected} on this chart — " +
                            "buy & hold ${"%+.2f%%".format(buyHold)}. Tap a strategy for details:")
                    .setItems(labels) { _, which -> showBacktestResult(results[which]) }
                    .setNegativeButton("Clear chart markers") { _, _ -> clearTradeMarkers() }
                    .show()
        }
    }

    private fun showBacktestResult(result: Backtester.Result) {
        val ctx = activity ?: return
        val pct = { v: Double -> "%+.2f%%".format(v) }
        val verdict = if (result.beatBuyHold) "BEAT buy & hold" else "did NOT beat buy & hold"
        val message = """
            |Strategy profit: ${pct(result.profitPercent)}
            |Buy & hold: ${pct(result.buyHoldPercent)}
            |=> ${result.presetName} $verdict
            |
            |Max drawdown: ${"%.2f%%".format(result.maxDrawdownPercent)}
            |Trades: ${result.tradeCount} (${"%.0f%%".format(result.winRatePercent)} profitable)
            |
            |No fees/slippage included. Past performance predicts nothing.
        """.trimMargin()
        AlertDialog.Builder(ctx, AlertDialog.THEME_DEVICE_DEFAULT_DARK)
                .setTitle(result.presetName)
                .setMessage(message)
                .setPositiveButton("Show trades on chart") { _, _ -> applyTradeMarkers(result) }
                .setNegativeButton("Close", null)
                .show()
    }

    private fun mainChart(): CombinedChart? =
            ChartListAdapter.data.charts[Overlay.Kind.None] as? CombinedChart

    // Draws green chevron-up markers under buys and red chevron-down markers
    // above sells, at the actual candle prices
    private fun applyTradeMarkers(result: Backtester.Result) {
        val chart = mainChart() ?: return
        val combined = chart.data as? CombinedData ?: return
        val ticks = data.lastTicks
        if (ticks.isEmpty()) return
        val ctx = activity?.applicationContext ?: return

        val buys = ArrayList<ChartEntry>()
        val sells = ArrayList<ChartEntry>()
        for ((entryIdx, exitIdx) in result.trades) {
            if (entryIdx < ticks.size) {
                val low = ticks[entryIdx].minPrice.toDouble()
                buys.add(ChartEntry(entryIdx.toFloat(), (low * 0.9985).toFloat()))
            }
            if (exitIdx != null && exitIdx < ticks.size) {
                val high = ticks[exitIdx].maxPrice.toDouble()
                sells.add(ChartEntry(exitIdx.toFloat(), (high * 1.0015).toFloat()))
            }
        }

        val sets = ArrayList<IScatterDataSet>()
        if (buys.isNotEmpty()) {
            val buySet = ScatterDataSet(buys, "Buy")
            buySet.setScatterShape(ScatterChart.ScatterShape.CHEVRON_UP)
            buySet.color = ContextCompat.getColor(ctx, R.color.md_green_500)
            buySet.scatterShapeSize = 40f
            buySet.setDrawValues(false)
            sets.add(buySet)
        }
        if (sells.isNotEmpty()) {
            val sellSet = ScatterDataSet(sells, "Sell")
            sellSet.setScatterShape(ScatterChart.ScatterShape.CHEVRON_DOWN)
            sellSet.color = ContextCompat.getColor(ctx, R.color.md_red_500)
            sellSet.scatterShapeSize = 40f
            sellSet.setDrawValues(false)
            sets.add(sellSet)
        }
        if (sets.isEmpty()) return

        combined.setData(ScatterData(sets))
        refreshCombinedRenderers(chart)
    }

    private fun clearTradeMarkers() {
        val chart = mainChart() ?: return
        val combined = chart.data as? CombinedData ?: return
        combined.setData(ScatterData())
        refreshCombinedRenderers(chart)
    }

    // A CombinedChart only creates sub-renderers when data is set on the chart
    // itself; after mutating CombinedData the scatter renderer must be rebuilt
    // or the markers silently don't draw
    private fun refreshCombinedRenderers(chart: CombinedChart) {
        (chart.renderer as? com.github.mikephil.charting.renderer.CombinedChartRenderer)
                ?.createRenderers()
        chart.notifyDataSetChanged()
        chart.invalidate()
    }

    private fun showCoinSearchDialog() {
        val ctx = activity ?: return
        if (coinPairItems.isEmpty()) return

        val container = android.widget.LinearLayout(ctx)
        container.orientation = android.widget.LinearLayout.VERTICAL
        val searchBox = android.widget.EditText(ctx)
        searchBox.hint = "Search coins..."
        searchBox.maxLines = 1
        container.addView(searchBox)
        val listView = android.widget.ListView(ctx)
        container.addView(listView)

        val listAdapter = android.widget.ArrayAdapter(ctx,
                android.R.layout.simple_list_item_1, ArrayList(coinPairItems))
        listView.adapter = listAdapter

        searchBox.addTextChangedListener(object : android.text.TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) = Unit
            override fun onTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) = Unit
            override fun afterTextChanged(s: android.text.Editable?) {
                // Match anywhere in "SYM-Name/CUR", not just the prefix
                val query = s?.toString()?.trim() ?: ""
                listAdapter.clear()
                listAdapter.addAll(coinPairItems.filter { it.contains(query, ignoreCase = true) })
                listAdapter.notifyDataSetChanged()
            }
        })

        val dialog = AlertDialog.Builder(ctx, AlertDialog.THEME_DEVICE_DEFAULT_DARK)
                .setTitle("Select coin")
                .setView(container)
                .setNegativeButton("Cancel") { d, _ -> d.dismiss() }
                .create()

        listView.setOnItemClickListener { _, _, position, _ ->
            val chosen = listAdapter.getItem(position)
            val index = coinPairItems.indexOf(chosen)
            if (index >= 0) {
                mainView?.spinner_coin_type?.setSelection(index)
            }
            dialog.dismiss()
        }
        dialog.show()
    }

    // Jump the chart to a coin/currency pair (used by the Market Cap card tap).
    // Setting the spinner selection fires its listener, which reloads the chart.
    fun selectCoinPair(symbol: String, currency: String) {
        val target = coinPairItems.indexOfFirst {
            var coinPart = it.substringBefore("/")
            if (coinPart.contains("-")) coinPart = coinPart.substringBefore("-")
            coinPart.equals(symbol, ignoreCase = true) &&
                    it.substringAfter("/").equals(currency, ignoreCase = true)
        }
        if (target >= 0) {
            activity?.runOnUiThread {
                mainView?.spinner_coin_type?.setSelection(target)
            }
        }
    }

    // Comma-grouped price display, e.g. 79,249.00; small-cap coins keep more decimals
    // USD pairs show one price line; other pairs add a USD conversion line
    private fun showUsdLine(show: Boolean) {
        mainView?.tv_usd_value?.visibility = if (show) View.VISIBLE else View.GONE
    }

    // Price change with decimals that match the price's magnitude, so float
    // noise like -0.010002 on a $68 coin reads as -0.01
    private fun formatDiff(diff: Float, price: Float): String =
            if (Math.abs(price) >= 1f) "%+.2f".format(Locale.US, diff)
            else "%+.6f".format(Locale.US, diff)

    private fun formatPrice(value: Float): String {
        val nf = java.text.NumberFormat.getNumberInstance(Locale.US)
        if (value >= 1f) {
            nf.minimumFractionDigits = 2
            nf.maximumFractionDigits = 2
        } else {
            nf.maximumFractionDigits = 6
        }
        return nf.format(value.toDouble())
    }

    private fun isInternetOn(): Boolean {

        // get Connectivity Manager object to check connection
        val connec: ConnectivityManager =
                activity?.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager

        // Check for network connections
        val state = connec.activeNetworkInfo?.state ?: return false
        return state == android.net.NetworkInfo.State.CONNECTED ||
                state == android.net.NetworkInfo.State.CONNECTING
    }

}
