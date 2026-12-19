#!/usr/bin/env bash
# Build and install universalcoind on a seed node prepared by seed-setup.sh.
# Run as the admin user (uvc), ideally inside tmux so a dropped SSH
# connection doesn't stop the build:
#
#   tmux new -s uvc
#   curl -fsSLO https://raw.githubusercontent.com/StormRulzz/UniVersalCoin/main/contrib/seed/build-node.sh
#   bash build-node.sh
#
# Re-run it any time to update the node to the latest code on main.
export LC_ALL=C.UTF-8
set -euo pipefail

REPO="https://github.com/StormRulzz/UniVersalCoin.git"
SRC="$HOME/UniVersalCoin"
JOBS="$(nproc)"
log() { echo "[uvc-build] $*"; }

log "Installing build dependencies"
sudo apt-get update -q
sudo DEBIAN_FRONTEND=noninteractive apt-get -y -q install \
  build-essential cmake pkgconf python3 libevent-dev libboost-dev git

if [ -d "$SRC/.git" ]; then
  log "Updating source"
  git -C "$SRC" fetch --depth 1 origin main
  git -C "$SRC" reset --hard origin/main
else
  log "Downloading source"
  git clone --depth 1 "$REPO" "$SRC"
fi
cd "$SRC"
log "Building commit $(git rev-parse --short HEAD) with $JOBS cores (30-60 minutes)"

# Seed node build: no wallet, GUI, tests or extra tools.
cmake -B build \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_GUI=OFF -DENABLE_WALLET=OFF -DBUILD_TESTS=OFF -DBUILD_BENCH=OFF \
  -DBUILD_FUZZ_BINARY=OFF -DWITH_ZMQ=OFF -DENABLE_IPC=OFF \
  -DBUILD_TX=OFF -DBUILD_UTIL=OFF -DBUILD_WALLET_TOOL=OFF
cmake --build build -j"$JOBS" --target bitcoind bitcoin-cli

log "Installing to /usr/local/bin"
sudo install -m 755 build/bin/universalcoind build/bin/universalcoin-cli /usr/local/bin/
universalcoind -version | head -1

# Older seed-setup.sh wrote rpcbind/rpcallowip outside a [test] section,
# which stops the node on testnet. RPC is localhost-only by default anyway.
sudo sed -i '/^rpcbind=127.0.0.1$/d; /^rpcallowip=127.0.0.1$/d' /etc/universalcoin/universalcoin.conf

log "(Re)starting the service"
sudo systemctl restart universalcoind
sleep 15
sudo systemctl --no-pager --lines=0 status universalcoind || true
sudo -u universalcoin universalcoin-cli -datadir=/var/lib/universalcoin \
  -conf=/etc/universalcoin/universalcoin.conf getblockchaininfo | grep -E '"chain"|"blocks"|"bestblockhash"' || true
log "Done. Node logs:  sudo journalctl -u universalcoind -f"
