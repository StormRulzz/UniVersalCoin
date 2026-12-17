#!/usr/bin/env bash
# UniVersalCoin block explorer on the seed server.
#
# Installs btc-rpc-explorer 3.4.0 with the UVC layer (uvc-coin.js, uvc-brand.py),
# gives it its own read-only RPC login on the local node, and serves it on
# port 80 through nginx. Safe to run again: it reinstalls the explorer cleanly
# and keeps the existing RPC login.
#
#   cd ~/UniVersalCoin && git pull && sudo bash contrib/explorer/setup-explorer.sh

set -euo pipefail

EXPLORER_VERSION="3.4.0"
APP_USER="uvcexplorer"
APP_DIR="/opt/uvc-explorer"
PKG_DIR="$APP_DIR/node_modules/btc-rpc-explorer"
ENV_DIR="/etc/uvc-explorer"
ENV_FILE="$ENV_DIR/explorer.env"
NODE_USER="universalcoin"
CONF="/etc/universalcoin/universalcoin.conf"
DATA_DIR="/var/lib/universalcoin"
LOCAL_PORT=3002
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

log() { printf '\n==> %s\n' "$*"; }
die() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "run with sudo"
[ -f "$CONF" ] || die "$CONF not found - run seed-setup.sh first"
for f in uvc-coin.js uvc-brand.py img/uvc-testnet.svg; do [ -f "$HERE/$f" ] || die "$HERE/$f missing"; done
cli() { sudo -u "$NODE_USER" /usr/local/bin/universalcoin-cli -conf="$CONF" -datadir="$DATA_DIR" "$@"; }

if grep -q '^testnet=1' "$CONF"; then RPC_PORT=19732; NET=testnet; else RPC_PORT=9732; NET=mainnet; fi
log "Node network: $NET (RPC port $RPC_PORT)"

log "Packages: Node.js, npm, nginx"
export DEBIAN_FRONTEND=noninteractive
apt-get -q update
apt-get -y -q install nodejs npm nginx python3 openssl
NODE_MAJOR="$(node -p 'process.versions.node.split(".")[0]')"
[ "$NODE_MAJOR" -ge 18 ] || die "Node.js 18+ needed, found $(node -v)"

log "Explorer user and RPC login"
id -u "$APP_USER" >/dev/null 2>&1 || adduser --system --group --home "$APP_DIR" --no-create-home "$APP_USER"
install -d -m 750 -o root -g "$APP_USER" "$ENV_DIR"
if [ -f "$ENV_FILE" ] && grep -q '^BTCEXP_BITCOIND_PASS=' "$ENV_FILE"; then
  RPC_PASS="$(sed -n 's/^BTCEXP_BITCOIND_PASS=//p' "$ENV_FILE")"
else
  RPC_PASS="$(openssl rand -hex 32)"
fi

# Read-only RPC calls the explorer needs; everything else is refused for this login.
WHITELIST="getblock,getblockcount,getblockhash,getblockheader,getblockstats,getbestblockhash,getblockchaininfo,getchaintips,getchaintxstats,getdeploymentinfo,getdifficulty,getindexinfo,getmempoolancestors,getmempooldescendants,getmempoolentry,getmempoolinfo,getrawmempool,getrawtransaction,decoderawtransaction,decodescript,gettxout,gettxoutsetinfo,getmininginfo,getnetworkhashps,getnetworkinfo,getnettotals,getpeerinfo,estimatesmartfee,validateaddress,uptime,help,getmemoryinfo,getrpcinfo,getzmqnotifications,getblocktemplate"

CONF_CHANGED=0
if ! grep -q '^rpcauth=explorer:' "$CONF"; then
  SALT="$(openssl rand -hex 16)"
  HMAC="$(printf '%s' "$RPC_PASS" | openssl dgst -sha256 -hmac "$SALT" -r | cut -d' ' -f1)"
  cat >> "$CONF" <<EOF

# --- block explorer (added by setup-explorer.sh) ---
# Full transaction index so the explorer can look up any transaction
txindex=1
# The explorer's own login, limited to the read-only calls below.
# The node's cookie login (used by universalcoin-cli) stays unrestricted.
rpcwhitelistdefault=0
rpcauth=explorer:$SALT\$$HMAC
rpcwhitelist=explorer:$WHITELIST
EOF
  CONF_CHANGED=1
else
  sed -i "s/^rpcwhitelist=explorer:.*/rpcwhitelist=explorer:$WHITELIST/" "$CONF"
fi

if [ "$CONF_CHANGED" = 1 ] || ! systemctl is-active -q universalcoind; then
  log "Restarting the node (txindex builds in the background)"
  systemctl restart universalcoind
fi
for _ in $(seq 1 60); do cli getblockcount >/dev/null 2>&1 && break; sleep 2; done
cli getblockcount >/dev/null 2>&1 || die "node RPC not answering - check: journalctl -u universalcoind -n 50"
echo "Node height: $(cli getblockcount)"

log "Installing btc-rpc-explorer $EXPLORER_VERSION into $APP_DIR (clean install)"
rm -rf "$APP_DIR"
install -d -m 755 -o root -g root "$APP_DIR"
( cd "$APP_DIR" && npm install --omit=dev --ignore-scripts --no-audit --no-fund "btc-rpc-explorer@$EXPLORER_VERSION" )
[ -f "$PKG_DIR/bin/www" ] || die "explorer install failed"

log "Applying UniVersalCoin settings and branding"
cat "$HERE/uvc-coin.js" >> "$PKG_DIR/app/coins/btc.js"
python3 "$HERE/uvc-brand.py" "$PKG_DIR"

# Genesis data, read from this node so it is always the chain actually running.
GENESIS="$(cli getblockhash 0)"
cli getblock "$GENESIS" 2 > /tmp/uvc-genesis-block.json
cli getblockstats 0 > /tmp/uvc-genesis-stats.json
CHAIN="$(cli getblockchaininfo | python3 -c 'import json,sys; print(json.load(sys.stdin)["chain"])')"
python3 - "$CHAIN" "$GENESIS" "$PKG_DIR/app/coins/uvc-genesis.json" <<'PYEOF'
import json, sys
chain, h, out = sys.argv[1:4]
b = json.load(open("/tmp/uvc-genesis-block.json"))
tx = b["tx"][0]
tx.update(blockhash=h, time=b["time"], blocktime=b["time"], confirmations=1)
stats = json.load(open("/tmp/uvc-genesis-stats.json"))
json.dump({"chain": chain, "blockhash": h, "coinbase": tx, "stats": stats}, open(out, "w"), indent=1)
PYEOF
rm -f /tmp/uvc-genesis-block.json /tmp/uvc-genesis-stats.json
echo "Genesis ($CHAIN): $GENESIS"
chown -R root:root "$APP_DIR"

log "Explorer settings: $ENV_FILE"
umask 027
cat > "$ENV_FILE" <<EOF
BTCEXP_HOST=127.0.0.1
BTCEXP_PORT=$LOCAL_PORT
BTCEXP_BITCOIND_HOST=127.0.0.1
BTCEXP_BITCOIND_PORT=$RPC_PORT
BTCEXP_BITCOIND_USER=explorer
BTCEXP_BITCOIND_PASS=$RPC_PASS
# No price lookups or third-party address services; the node login is read-only
BTCEXP_PRIVACY_MODE=true
BTCEXP_NO_RATES=true
BTCEXP_DEMO=false
BTCEXP_RPC_ALLOWALL=false
BTCEXP_FILESYSTEM_CACHE_DIR=/var/cache/uvc-explorer
NODE_ENV=production
EOF
umask 022
chown root:"$APP_USER" "$ENV_FILE"
chmod 640 "$ENV_FILE"

log "systemd service: uvc-explorer"
cat > /etc/systemd/system/uvc-explorer.service <<EOF
[Unit]
Description=UniVersalCoin block explorer
After=network-online.target universalcoind.service
Wants=network-online.target

[Service]
User=$APP_USER
Group=$APP_USER
WorkingDirectory=$PKG_DIR
EnvironmentFile=$ENV_FILE
ExecStart=/usr/bin/node bin/www
Restart=on-failure
RestartSec=5
CacheDirectory=uvc-explorer

# Hardening
NoNewPrivileges=true
PrivateTmp=true
PrivateDevices=true
ProtectSystem=strict
ProtectHome=true
ProtectKernelTunables=true
ProtectKernelModules=true
ProtectControlGroups=true
RestrictSUIDSGID=true
LockPersonality=true
MemoryMax=1G

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable -q uvc-explorer
systemctl restart uvc-explorer

log "nginx on port 80"
cat > /etc/nginx/conf.d/uvc-ratelimit.conf <<'EOF'
limit_req_zone $binary_remote_addr zone=uvcexp:10m rate=10r/s;
EOF
cat > /etc/nginx/sites-available/uvc-explorer <<EOF
server {
    listen 80 default_server;
    listen [::]:80 default_server;
    server_name _;
    server_tokens off;

    location / {
        limit_req zone=uvcexp burst=40 nodelay;
        proxy_pass http://127.0.0.1:$LOCAL_PORT;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_read_timeout 60s;
    }
}
EOF
rm -f /etc/nginx/sites-enabled/default
ln -sf /etc/nginx/sites-available/uvc-explorer /etc/nginx/sites-enabled/uvc-explorer
nginx -t
systemctl enable -q nginx
systemctl reload nginx || systemctl restart nginx
ufw allow 80/tcp comment 'UniVersalCoin explorer (HTTP)' >/dev/null

log "Waiting for the explorer"
for _ in $(seq 1 45); do
  code="$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1/ || true)"
  [ "$code" = 200 ] && break
  sleep 2
done
[ "${code:-}" = 200 ] || die "explorer not answering (HTTP ${code:-none}) - check: journalctl -u uvc-explorer -n 50"

IP="$(hostname -I | awk '{print $1}')"
log "Done. Explorer: http://$IP/"
