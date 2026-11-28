import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/alerts.dart';
import 'data/analytics.dart';
import 'data/app_state.dart';
import 'ui/analysis_page.dart';
import 'ui/market_page.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  await Analytics.init();
  await AppState.instance.init();
  runApp(const CryptoTaApp());
  unawaited(scheduleBackgroundWork());
}

/// The most the system text size setting may enlarge text in this app.
const maxAppTextScale = 1.5;

class CryptoTaApp extends StatelessWidget {
  const CryptoTaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Crypto-TA',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      // Charts, tables of numbers and dialogs here are dense. Past this
      // point larger system text made dialogs wrap one letter to a line.
      builder: (context, child) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: maxAppTextScale,
        child: child!,
      ),
      home: const HomePage(),
    );
  }
}

/// The two pages and how to move between them, by the room there is:
///
/// * wide and tall (a tablet): the market list beside the chart;
/// * short (a phone on its side): a navigation rail on the left;
/// * otherwise: a navigation bar at the bottom.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  // Global keys: the pages keep their state when the layout changes shape.
  final _chartKey = GlobalKey();
  final _marketKey = GlobalKey();
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Analytics.screen('detail_analysis');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _select(int tab) {
    if (tab == _tab) return;
    setState(() => _tab = tab);
    Analytics.screen(tab == 0 ? 'detail_analysis' : 'market_cap');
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

  static const _destinations = [
    (
      icon: Icons.candlestick_chart_outlined,
      selected: Icons.candlestick_chart,
      label: 'Chart',
    ),
    (
      icon: Icons.format_list_bulleted,
      selected: Icons.format_list_bulleted,
      label: 'Markets',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final twoPane = size.width >= twoPaneMinWidth && size.height >= 600;
    final rail = !twoPane && size.height < compactMaxHeight;

    final chart = AnalysisPage(key: _chartKey);
    final market = MarketPage(
      key: _marketKey,
      highlightSelected: twoPane,
      onOpenChart: () => _select(0),
    );

    if (twoPane) {
      return Scaffold(
        body: SafeArea(
          child: Row(
            children: [
              SizedBox(
                width: (size.width * 0.36).clamp(320.0, 400.0),
                child: market,
              ),
              const VerticalDivider(width: 1, color: appBorder),
              Expanded(child: chart),
            ],
          ),
        ),
      );
    }

    final pages = IndexedStack(index: _tab, children: [chart, market]);
    // Back on Markets returns to the chart before leaving the app.
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _tab != 0) _select(0);
      },
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        body: SafeArea(
          bottom: rail,
          child: rail
              ? Row(
                  children: [
                    NavigationRail(
                      minWidth: 64,
                      labelType: NavigationRailLabelType.all,
                      selectedIndex: _tab,
                      onDestinationSelected: _select,
                      destinations: [
                        for (final d in _destinations)
                          NavigationRailDestination(
                            icon: Icon(d.icon),
                            selectedIcon: Icon(d.selected),
                            label: Text(d.label),
                          ),
                      ],
                    ),
                    const VerticalDivider(width: 1, color: appBorder),
                    Expanded(child: pages),
                  ],
                )
              : pages,
        ),
        bottomNavigationBar: rail
            ? null
            : BarTextScale(
                child: NavigationBar(
                  selectedIndex: _tab,
                  onDestinationSelected: _select,
                  destinations: [
                    for (final d in _destinations)
                      NavigationDestination(
                        icon: Icon(d.icon),
                        selectedIcon: Icon(d.selected),
                        label: d.label,
                      ),
                  ],
                ),
              ),
      ),
    );
  }
}
