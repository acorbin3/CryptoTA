import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/alerts.dart';
import 'data/analytics.dart';
import 'data/app_state.dart';
import 'ui/analysis_page.dart';
import 'ui/market_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  await Analytics.init();
  await AppState.instance.init();
  runApp(const CryptoTaApp());
  unawaited(scheduleBackgroundWork());
}

const tabBarColor = Color(0xFF37474F);
const accentColor = Color(0xFFFF4081);

class CryptoTaApp extends StatelessWidget {
  const CryptoTaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Crypto-TA',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.black,
        colorScheme: ColorScheme.fromSeed(
          seedColor: accentColor,
          brightness: Brightness.dark,
          primary: accentColor,
          secondary: accentColor,
          surface: const Color(0xFF212121),
        ),
        useMaterial3: true,
        // Floating, and lifted clear of the chart's bottom bar: a snackbar
        // must not cover (and swallow taps on) the buttons there.
        snackBarTheme: const SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          insetPadding: EdgeInsets.fromLTRB(12, 5, 12, 62),
        ),
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final TabController _tabs = TabController(length: 2, vsync: this);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tabs.addListener(_onTab);
    Analytics.screen('detail_analysis');
  }

  int _lastTab = 0;

  void _onTab() {
    if (_tabs.index != _lastTab) {
      _lastTab = _tabs.index;
      Analytics.screen(_lastTab == 0 ? 'detail_analysis' : 'market_cap');
    }
    setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabs.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final app = AppState.instance;
    if (state == AppLifecycleState.resumed) {
      app.resume();
      app.loadChart();
      app.loadMarkets();
      app.refreshAlerts();
    } else if (state == AppLifecycleState.paused) {
      app.pause();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Back on the Market Cap tab returns to the chart before leaving the app.
    return PopScope(
      canPop: _tabs.index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _tabs.index != 0) _tabs.animateTo(0);
      },
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        body: Column(
          children: [
            Material(
              color: tabBarColor,
              child: SafeArea(
                bottom: false,
                child: BarTextScale(
                  child: TabBar(
                    controller: _tabs,
                    indicatorColor: accentColor,
                    indicatorWeight: 3,
                    indicatorSize: TabBarIndicatorSize.tab,
                    labelColor: Colors.white,
                    unselectedLabelColor: Colors.white70,
                    dividerColor: Colors.transparent,
                    labelStyle: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                    tabs: const [
                      Tab(child: _TabLabel('DETAIL ANALYSIS')),
                      Tab(child: _TabLabel('MARKET CAP')),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              // keeps content out from under the notch in landscape
              child: SafeArea(
                top: false,
                bottom: false,
                child: TabBarView(
                  controller: _tabs,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    const AnalysisPage(),
                    MarketPage(onOpenChart: () => _tabs.animateTo(0)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A tab title that shrinks to fit its tab instead of being clipped.
class _TabLabel extends StatelessWidget {
  final String text;
  const _TabLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text, maxLines: 1, softWrap: false),
    );
  }
}
