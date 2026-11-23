#!/bin/sh
# Refreshes app/src/main/assets/coins_seed.json, the coin catalog snapshot
# bundled in the APK so a first launch has a coin list before any network call.
# Run before cutting a release: ./tools/update_coin_seed.sh
set -eu
cd "$(dirname "$0")/.."
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
curl -fsS -m 60 -H "Accept: application/json" \
  "https://api.coingecko.com/api/v3/coins/markets?vs_currency=usd&order=market_cap_desc&per_page=250&page=1&sparkline=false" \
  -o "$tmp"
python3 - "$tmp" app/src/main/assets/coins_seed.json <<'PY'
import json, sys
markets = json.load(open(sys.argv[1]))
if not isinstance(markets, list) or len(markets) < 200:
    sys.exit("unexpected response from CoinGecko, seed left unchanged")
seed = [{"id": m["id"], "symbol": m["symbol"], "name": m["name"],
         "market_cap_rank": m.get("market_cap_rank")}
        for m in markets if m.get("id") and m.get("symbol")]
json.dump(seed, open(sys.argv[2], "w"), separators=(",", ":"), ensure_ascii=False)
print("wrote", len(seed), "coins")
PY
