#!/usr/bin/env bash
# Check the UVC coin entry with the official Komodo DeFi Framework (KDF)
# before submitting it: starts KDF with a throwaway wallet, connects UVC to
# both ElectrumX servers over SSL, and prints the address and balance.
# Nothing is sent and no real wallet is used. Run as a normal user:
#
#   cd ~/UniVersalCoin && git pull && bash contrib/komodo/kdf-check.sh

export LC_ALL=C.UTF-8
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="$HOME/kdf-check"
mkdir -p "$WORK" && cd "$WORK"
command -v unzip >/dev/null || { echo "needs unzip: sudo apt-get install -y unzip" >&2; exit 1; }

if [ ! -x ./kdf ]; then
  echo "==> Downloading the latest KDF release (Linux)"
  URL="$(curl -fsSL https://api.github.com/repos/KomodoPlatform/komodo-defi-framework/releases/latest \
    | python3 -c 'import json,sys
d=json.load(sys.stdin)
for a in d["assets"]:
    n=a["name"].lower()
    if "linux" in n and n.endswith(".zip") and "arm" not in n and "aarch" not in n:
        print(a["browser_download_url"]); break')"
  [ -n "$URL" ] || { echo "no Linux asset found in the latest release" >&2; exit 1; }
  echo "$URL"
  curl -fsSL -o kdf.zip "$URL"
  unzip -oq kdf.zip
  BIN="$(find . -maxdepth 3 -type f \( -name kdf -o -name mm2 \) | head -1)"
  [ -n "$BIN" ] || { echo "kdf binary not found in the zip" >&2; exit 1; }
  [ "$BIN" = ./kdf ] || mv "$BIN" ./kdf
  chmod +x ./kdf
fi

echo "==> Coins file: official list + UVC entry"
curl -fsSL -o coins.official https://raw.githubusercontent.com/GLEECBTC/coins/master/coins
python3 - "$HERE/coins-entry.json" <<'PY'
import json, sys
coins = [c for c in json.load(open("coins.official")) if c.get("coin") != "UVC"]
coins.append(json.load(open(sys.argv[1])))
json.dump(coins, open("coins", "w"))
PY

RPCPASS="$(openssl rand -hex 16)Aa1!"
SEED="$(openssl rand -hex 32)"          # throwaway test wallet, deleted afterwards
cat > MM2.json <<JSON
{"gui":"uvc-check","netid":6133,"rpc_password":"$RPCPASS","passphrase":"$SEED","dbdir":"$WORK/db","rpcport":7783,"i_am_seed":false,"disable_p2p":true}
JSON
mkdir -p db
./kdf > kdf.log 2>&1 &
KPID=$!
trap 'kill $KPID 2>/dev/null; rm -rf "$WORK/db" "$WORK/MM2.json"' EXIT
UP=0
for _ in $(seq 1 30); do
  kill -0 $KPID 2>/dev/null || break
  curl -s -o /dev/null 127.0.0.1:7783 && { UP=1; break; }
  sleep 1
done
if [ "$UP" != 1 ]; then
  echo "KDF did not start. Last lines of its log:" >&2
  tail -n 30 kdf.log >&2
  exit 1
fi

rpc() { curl -s --url http://127.0.0.1:7783 --data "$1" || echo "(no answer from KDF - see $WORK/kdf.log)"; echo; }
echo "==> Enable UVC through both ElectrumX servers (SSL)"
rpc "{\"userpass\":\"$RPCPASS\",\"method\":\"electrum\",\"coin\":\"UVC\",\"servers\":[{\"url\":\"electrum1.universalcoin.org.uk:50002\",\"protocol\":\"SSL\"},{\"url\":\"electrum2.universalcoin.org.uk:50012\",\"protocol\":\"SSL\"}]}"
echo "==> Balance of the throwaway address"
rpc "{\"userpass\":\"$RPCPASS\",\"method\":\"my_balance\",\"coin\":\"UVC\"}"
echo "==> Current block height seen by KDF"
rpc "{\"userpass\":\"$RPCPASS\",\"mmrpc\":\"2.0\",\"method\":\"get_current_mtp\",\"params\":{\"coin\":\"UVC\"}}"
echo "==> Validate an address"
rpc "{\"userpass\":\"$RPCPASS\",\"method\":\"validateaddress\",\"coin\":\"UVC\",\"address\":\"uvc1qmh59h0f698540jrwtl9mz2gacty6ejl3zfzwx6\"}"
echo "Done. A \"result\":\"success\" line and a uvc1... address above mean the entry works. Log: $WORK/kdf.log"
