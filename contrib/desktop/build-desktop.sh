#!/usr/bin/env bash
# Build UniVersalCoin with the wallet on a desktop Linux or WSL (Ubuntu).
#
#   curl -fsSLO https://raw.githubusercontent.com/StormRulzz/UniVersalCoin/main/contrib/desktop/build-desktop.sh
#   bash build-desktop.sh
#
# Re-run any time to update to the latest code on main.
export LC_ALL=C.UTF-8
set -euo pipefail

REPO="https://github.com/StormRulzz/UniVersalCoin.git"
SRC="$HOME/UniVersalCoin"
BIN="$HOME/.local/bin"
JOBS="$(nproc)"
log() { echo "[uvc-build] $*"; }

log "Installing build dependencies (asks for your Ubuntu password)"
sudo apt-get update -q
sudo DEBIAN_FRONTEND=noninteractive apt-get -y -q install \
  build-essential cmake pkgconf python3 libevent-dev libboost-dev libsqlite3-dev libssl-dev git

if [ -d "$SRC/.git" ]; then
  log "Updating source"
  git -C "$SRC" fetch --depth 1 origin main
  git -C "$SRC" reset --hard origin/main
else
  log "Downloading source"
  git clone --depth 1 "$REPO" "$SRC"
fi
cd "$SRC"
log "Building commit $(git rev-parse --short HEAD) with $JOBS cores"

cmake -B build \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_GUI=OFF -DENABLE_WALLET=ON -DBUILD_TESTS=OFF -DBUILD_BENCH=OFF \
  -DBUILD_FUZZ_BINARY=OFF -DWITH_ZMQ=OFF -DENABLE_IPC=OFF
cmake --build build -j"$JOBS" --target bitcoind bitcoin-cli

mkdir -p "$BIN"
install -m 755 build/bin/universalcoind build/bin/universalcoin-cli "$BIN/"
if ! grep -q 'HOME/.local/bin' "$HOME/.profile" 2>/dev/null; then
  # Written literally on purpose: expanded when .profile runs.
  # shellcheck disable=SC2016
  echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.profile"
fi
"$BIN/universalcoind" -version | head -1

# Node config: mainnet by default (use -testnet for the test network);
# each network connects straight to the public seed node.
CONF="$HOME/.universalcoin/universalcoin.conf"
mkdir -p "$HOME/.universalcoin"
if [ ! -f "$CONF" ]; then
  cat > "$CONF" <<'EOF'
server=1
fallbackfee=0.0001
[main]
addnode=seed.universalcoin.org.uk:9733
[test]
addnode=seed.universalcoin.org.uk:19733
EOF
elif grep -qx 'testnet=1' "$CONF"; then
  # Older config from this script defaulted to testnet: switch it to mainnet.
  cp "$CONF" "$CONF.bak-testnet"
  sed -i '/^testnet=1$/d' "$CONF"
  if ! grep -qx '\[main\]' "$CONF"; then
    sed -i 's/^\[test\]$/[main]\naddnode=seed.universalcoin.org.uk:9733\n[test]/' "$CONF"
  fi
  log "Switched $CONF to mainnet (old copy: $CONF.bak-testnet)"
fi
log "Done. Close and reopen Ubuntu (or run: source ~/.profile), then:"
log "  universalcoind -daemon"
