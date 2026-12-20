#!/usr/bin/env bash
# ElectrumX server for the UniVersalCoin mainnet node on this server.
#
# Light wallets and the Komodo/Gleec DEX talk to the chain through ElectrumX.
# This installs ElectrumX (spesmilo, pinned commit) with UVC support, gives it
# its own limited RPC login on the local node, gets a Let's Encrypt
# certificate for the host name, and serves:
#   50001 TCP   50002 SSL   50004 WSS (websocket, for web wallets)
# Safe to run again.
#
#   cd ~/UniVersalCoin && git pull && sudo bash contrib/electrumx/setup-electrumx.sh electrum1.universalcoin.org.uk
#
# The host name needs a DNS A record pointing at this server first.
# Needs the mainnet node from contrib/seed/add-mainnet.sh and nginx from
# contrib/explorer (port 80 answers the Let's Encrypt check).

set -euo pipefail

HOST="${1:-}"
EX_COMMIT="8ee4d14"                      # spesmilo/electrumx, 17 Dec 2026
EX_REPO="https://github.com/spesmilo/electrumx.git"
APP_USER="electrumx"
APP_DIR="/opt/electrumx"
DB_DIR="/var/lib/electrumx"
ENV_DIR="/etc/electrumx"
ENV_FILE="$ENV_DIR/electrumx.env"
CONF="/etc/universalcoin/mainnet.conf"
DATA_DIR="/var/lib/universalcoin-main"
SERVICE="universalcoind-main"
NODE_USER="universalcoin"
ACME="/var/www/letsencrypt"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

log() { printf '\n==> %s\n' "$*"; }
die() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "run with sudo"
[[ "$HOST" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$ ]] \
  || die "usage: setup-electrumx.sh <host name>, e.g. electrum1.universalcoin.org.uk"
[ -f "$CONF" ] || die "$CONF not found - run contrib/seed/add-mainnet.sh first"
[ -f "$HERE/uvc_coins.py" ] || die "$HERE/uvc_coins.py missing"
cli() { sudo -u "$NODE_USER" /usr/local/bin/universalcoin-cli -conf="$CONF" -datadir="$DATA_DIR" "$@"; }

log "Packages"
export DEBIAN_FRONTEND=noninteractive
apt-get -q update
apt-get -y -q install git python3 python3-venv python3-dev build-essential libleveldb-dev certbot dnsutils openssl curl

log "DNS check for $HOST"
MY_IPS="$(hostname -I)"
DNS_IP=""
for r in 1.1.1.1 8.8.8.8 ""; do
  DNS_IP="$(dig +short +time=5 +tries=2 A "$HOST" ${r:+@$r} | grep -E '^[0-9.]+$' | tail -1)"
  [ -n "$DNS_IP" ] && break
done
if [ -z "$DNS_IP" ] || ! grep -qw -- "$DNS_IP" <<<"$MY_IPS"; then
  die "DNS for $HOST points to '${DNS_IP:-nothing}', not to this server ($MY_IPS). Add the A record (DNS only), wait a few minutes, run again."
fi
echo "DNS OK: $HOST -> $DNS_IP"

log "ElectrumX user and RPC login on the node"
id -u "$APP_USER" >/dev/null 2>&1 || adduser --system --group --home "$DB_DIR" --no-create-home "$APP_USER"
install -d -m 750 -o root -g "$APP_USER" "$ENV_DIR"
install -d -m 750 -o "$APP_USER" -g "$APP_USER" "$DB_DIR"
if [ -f "$ENV_FILE" ] && grep -q '^DAEMON_URL=' "$ENV_FILE"; then
  RPC_PASS="$(sed -n 's|^DAEMON_URL=http://electrumx:\([0-9a-f]*\)@.*|\1|p' "$ENV_FILE")"
fi
[ -n "${RPC_PASS:-}" ] || RPC_PASS="$(openssl rand -hex 32)"

# Only the calls ElectrumX makes. sendrawtransaction is needed so wallets can broadcast.
WHITELIST="getblock,getblockcount,getblockhash,getblockheader,getblockchaininfo,getindexinfo,getmempoolinfo,getnetworkinfo,getrawmempool,getrawtransaction,gettxspendingprevout,sendrawtransaction,testmempoolaccept,submitpackage,estimatesmartfee,help"

CONF_CHANGED=0
grep -q '^txindex=1' "$CONF" || { printf '\ntxindex=1\n' >> "$CONF"; CONF_CHANGED=1; }
SALT="$(openssl rand -hex 16)"
HMAC="$(printf '%s' "$RPC_PASS" | openssl dgst -sha256 -hmac "$SALT" -r | cut -d' ' -f1)"
if grep -q '^rpcauth=electrumx:' "$CONF"; then
  # Always rewrite the login from the password ElectrumX will use, so the two
  # can never drift apart (e.g. after an earlier run stopped half way).
  sed -i "s|^rpcauth=electrumx:.*|rpcauth=electrumx:$SALT\$$HMAC|" "$CONF"
  CONF_CHANGED=1
fi
if ! grep -q '^rpcauth=electrumx:' "$CONF"; then
  cat >> "$CONF" <<EOF

# --- ElectrumX (added by setup-electrumx.sh) ---
rpcwhitelistdefault=0
rpcauth=electrumx:$SALT\$$HMAC
rpcwhitelist=electrumx:$WHITELIST
EOF
  CONF_CHANGED=1
else
  sed -i "s/^rpcwhitelist=electrumx:.*/rpcwhitelist=electrumx:$WHITELIST/" "$CONF"
fi
if [ "$CONF_CHANGED" = 1 ] || ! systemctl is-active -q "$SERVICE"; then
  log "Restarting $SERVICE"
  systemctl restart "$SERVICE"
fi
for _ in $(seq 1 60); do cli getblockcount >/dev/null 2>&1 && break; sleep 2; done
cli getblockcount >/dev/null 2>&1 || die "node RPC not answering - check: journalctl -u $SERVICE -n 50"
echo "Node height: $(cli getblockcount)"
for _ in $(seq 1 150); do
  cli getindexinfo txindex 2>/dev/null | grep -q '"synced": true' && break; sleep 2
done
cli getindexinfo txindex | grep -q '"synced": true' || die "txindex still building - wait a few minutes and run again"

log "Installing ElectrumX $EX_COMMIT into $APP_DIR (clean install)"
systemctl stop electrumx 2>/dev/null || true
rm -rf "$APP_DIR"
git clone -q "$EX_REPO" "$APP_DIR/src"
git -C "$APP_DIR/src" -c advice.detachedHead=false checkout -q "$EX_COMMIT"
python3 -m venv "$APP_DIR/venv"
"$APP_DIR/venv/bin/pip" install -q --upgrade pip
"$APP_DIR/venv/bin/pip" install -q "$APP_DIR/src[leveldb]"
COINS_PY="$("$APP_DIR/venv/bin/python" -c 'import electrumx.lib.coins as c; print(c.__file__)')"
cat "$HERE/uvc_coins.py" >> "$COINS_PY"
"$APP_DIR/venv/bin/python" -c "from electrumx.lib.coins import Coin; Coin.lookup_coin_class('UniVersalCoin','mainnet')" \
  || die "UVC coin class did not load"

log "Certificate for $HOST"
[ -d "$ACME" ] || die "$ACME missing - run contrib/explorer/setup-https.sh first (nginx answers the Let's Encrypt check)"
cat > /etc/letsencrypt/renewal-hooks/deploy/electrumx-cert.sh <<EOF
#!/bin/sh
# Copy the renewed certificate where ElectrumX can read it, then restart it.
[ -d /etc/letsencrypt/live/$HOST ] || exit 0
install -m 640 -o root -g $APP_USER /etc/letsencrypt/live/$HOST/fullchain.pem $ENV_DIR/cert.pem
install -m 640 -o root -g $APP_USER /etc/letsencrypt/live/$HOST/privkey.pem $ENV_DIR/key.pem
systemctl try-restart electrumx 2>/dev/null || true
EOF
chmod 755 /etc/letsencrypt/renewal-hooks/deploy/electrumx-cert.sh
certbot certonly --webroot -w "$ACME" -d "$HOST" --non-interactive --agree-tos \
  --register-unsafely-without-email --keep-until-expiring
RENEWED_DOMAINS="$HOST" sh /etc/letsencrypt/renewal-hooks/deploy/electrumx-cert.sh

log "ElectrumX settings and service"
cat > "$ENV_FILE" <<EOF
COIN=UniVersalCoin
NET=mainnet
DB_ENGINE=leveldb
DB_DIRECTORY=$DB_DIR
DAEMON_URL=http://electrumx:$RPC_PASS@127.0.0.1:9732/
SERVICES=tcp://:50001,ssl://:50002,wss://:50004,rpc://127.0.0.1:8000
REPORT_SERVICES=tcp://$HOST:50001,ssl://$HOST:50002,wss://$HOST:50004
SSL_CERTFILE=$ENV_DIR/cert.pem
SSL_KEYFILE=$ENV_DIR/key.pem
PEER_DISCOVERY=self
PEER_ANNOUNCE=
CACHE_MB=400
EOF
chown root:"$APP_USER" "$ENV_FILE"; chmod 640 "$ENV_FILE"

cat > /etc/systemd/system/electrumx.service <<EOF
[Unit]
Description=ElectrumX server for UniVersalCoin
After=network.target $SERVICE.service
Wants=$SERVICE.service

[Service]
User=$APP_USER
Group=$APP_USER
EnvironmentFile=$ENV_FILE
ExecStart=$APP_DIR/venv/bin/electrumx_server
ExecStop=$APP_DIR/venv/bin/electrumx_rpc -p 8000 stop
TimeoutStopSec=60
Restart=on-failure
RestartSec=10
LimitNOFILE=8192
NoNewPrivileges=true
ProtectSystem=full
PrivateTmp=true

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable -q electrumx
systemctl restart electrumx

ufw allow 50001/tcp comment 'UVC ElectrumX TCP' >/dev/null
ufw allow 50002/tcp comment 'UVC ElectrumX SSL' >/dev/null
ufw allow 50004/tcp comment 'UVC ElectrumX WSS' >/dev/null

log "Waiting for ElectrumX to catch up with the node"
NODE_H="$(cli getblockcount)"
EX_H=-1
for _ in $(seq 1 180); do
  EX_H="$("$APP_DIR/venv/bin/electrumx_rpc" -p 8000 getinfo 2>/dev/null | python3 -c 'import json,sys; print(json.load(sys.stdin)["db height"])' 2>/dev/null || echo -1)"
  [ "$EX_H" -ge "$NODE_H" ] 2>/dev/null && break
  sleep 5
done
echo "ElectrumX height: $EX_H (node $NODE_H)"

log "Checking the SSL port from outside the service"
REPLY="$(printf '{"id":1,"method":"server.version","params":["check","1.4"]}\n' \
  | timeout 15 openssl s_client -quiet -connect "$HOST:50002" -servername "$HOST" -verify_return_error 2>/dev/null | head -1 || true)"
echo "$REPLY"
grep -q ElectrumX <<<"$REPLY" || die "SSL check failed - see: journalctl -u electrumx -n 50"
echo "Done. ElectrumX for UVC: $HOST  TCP 50001  SSL 50002  WSS 50004"
