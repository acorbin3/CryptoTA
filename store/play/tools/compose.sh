#!/bin/bash
# Builds the Google Play screenshots from Android captures of
# flutter_app/.maestro/store_screens.yaml. Run from store/.
# usage: bash play/tools/compose.sh <folder holding the store_*.png captures>
set -e
S="$1"
mkdir -p play/captures
one() { # srcname outname headline sub
  cp "$(find "$S" -name "store_$1.png" | head -1)" "play/captures/$2.png"
  swift appstore/tools/compose.swift "play/captures/$2.png" "$TMPDIR/tmp_play.png" "$3" "$4" 1080 2160
  sips -s format jpeg -s formatOptions 92 "$TMPDIR/tmp_play.png" --out "play/screenshots/$2.jpg" >/dev/null
}
one indicators  01-indicators "50+ technical indicators" "RSI, MACD, Bollinger Bands and more"
one chart_plain 02-chart      "Clean, readable charts" "13 time periods with live prices"
one tray        03-tray       "Find any indicator fast" "Search, filter by group, tune every setting"
one backtest    04-backtest   "Backtest six strategies" "Ranked against buy and hold"
one trades      05-trades     "See every trade on the chart" "Where a strategy bought and sold"
one coin_search 06-search     "Hundreds of coins" "Priced in USD, BTC or ETH"
one market      07-market     "The market at a glance" "Prices, trends and your favorites"
one alert       08-alert      "Set a price alert" "A notification when a coin crosses your price"
