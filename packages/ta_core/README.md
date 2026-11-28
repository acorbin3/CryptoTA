# ta_core

The indicator maths (`indicators.dart`, `overlay_defs.dart`) and the strategy
backtester (`backtester.dart`) used by both Crypto-TA (`../../flutter_app`)
and Stock-TA (`~/Projects/StockTA`). Each app depends on this folder by path,
so a fix made here reaches both; neither app keeps its own copy.

Run the tests with `flutter test` in this folder.
