#!/usr/bin/env bash
# Solo mining pool (ckpool) for UniVersalCoin on the server, so an ASIC such as
# a Bitaxe can mine UVC directly and keep blocks coming whoever else mines.
#
#   cd ~/UniVersalCoin && git pull && sudo bash contrib/mining/setup-solo-pool.sh
#
# Miner settings afterwards (Bitaxe: Settings -> Stratum):
#   Stratum URL:  universalcoin.org.uk     Port: 3333
#   User:         your UVC address (uvc1...)  - block rewards go straight to it
#   Password:     x
#
# Solo mode: whoever finds a block gets the whole reward at the address they
# use as their username. Nothing is pooled or paid out by the server.
# Tested on a UVC test chain (ckpool solved a block, the node accepted it).
# Safe to run again.

export LC_ALL=C.UTF-8
set -euo pipefail

CK_REPO="https://bitbucket.org/ckolivas/ckpool.git"
CK_COMMIT="4a276c3e"                     # ckpool 1.9.1, 20 Dec 2026
APP_USER="ckpool"
SRC_DIR="/opt/ckpool-src"
ETC="/etc/ckpool"
CONF_FILE="$ETC/ckpool.conf"
LOG_DIR="/var/log/ckpool"
PORT=3333
CONF="/etc/universalcoin/mainnet.conf"
DATA_DIR="/var/lib/universalcoin-main"
SERVICE="universalcoind-main"
NODE_USER="universalcoin"

log() { printf '\n==> %s\n' "$*"; }
die() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "run with sudo"
[ -f "$CONF" ] || die "$CONF not found - run contrib/seed/add-mainnet.sh first"
cli() { sudo -u "$NODE_USER" /usr/local/bin/universalcoin-cli -conf="$CONF" -datadir="$DATA_DIR" "$@"; }

log "Packages"
export DEBIAN_FRONTEND=noninteractive
apt-get -q update
apt-get -y -q install git build-essential autoconf automake libtool pkg-config yasm libzmq3-dev openssl python3

log "ckpool $CK_COMMIT"
if [ -x /usr/local/bin/ckpool ] && [ "$(git -C "$SRC_DIR" rev-parse --short=8 HEAD 2>/dev/null)" = "$CK_COMMIT" ]; then
  echo "already built"
else
  rm -rf "$SRC_DIR"
  git clone -q "$CK_REPO" "$SRC_DIR"
  git -C "$SRC_DIR" -c advice.detachedHead=false checkout -q "$CK_COMMIT"
  ( cd "$SRC_DIR" && ./autogen.sh >/dev/null && ./configure --without-ckdb >/dev/null && make -j"$(nproc)" >/dev/null )
  systemctl stop ckpool 2>/dev/null || true
  install -m 755 "$SRC_DIR/src/ckpool" /usr/local/bin/ckpool
fi

log "ckpool user and node login"
id -u "$APP_USER" >/dev/null 2>&1 || adduser --system --group --no-create-home "$APP_USER"
install -d -m 750 -o root -g "$APP_USER" "$ETC"
install -d -m 750 -o "$APP_USER" -g "$APP_USER" "$LOG_DIR"
RPC_PASS=""
[ -f "$CONF_FILE" ] && RPC_PASS="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["btcd"][0]["pass"])' "$CONF_FILE" 2>/dev/null || true)"
[ -n "$RPC_PASS" ] || RPC_PASS="$(openssl rand -hex 32)"

# The calls ckpool makes, plus read-only status calls.
WHITELIST="getblocktemplate,submitblock,validateaddress,decoderawtransaction,getbestblockhash,getblockcount,getblockhash,getblockheader,getblock,getrawtransaction,sendrawtransaction,preciousblock,getnetworkinfo,getblockchaininfo,getmininginfo,help"
SALT="$(openssl rand -hex 16)"
HMAC="$(printf '%s' "$RPC_PASS" | openssl dgst -sha256 -hmac "$SALT" -r | cut -d' ' -f1)"
if grep -q '^rpcauth=ckpool:' "$CONF"; then
  sed -i "s|^rpcauth=ckpool:.*|rpcauth=ckpool:$SALT\$$HMAC|" "$CONF"
  sed -i "s/^rpcwhitelist=ckpool:.*/rpcwhitelist=ckpool:$WHITELIST/" "$CONF"
else
  grep -q '^rpcwhitelistdefault=0' "$CONF" || printf '\nrpcwhitelistdefault=0\n' >> "$CONF"
  cat >> "$CONF" <<EOF

# --- ckpool solo mining (added by setup-solo-pool.sh) ---
rpcauth=ckpool:$SALT\$$HMAC
rpcwhitelist=ckpool:$WHITELIST
EOF
fi
log "Restarting $SERVICE"
systemctl restart "$SERVICE"
for _ in $(seq 1 60); do cli getblockcount >/dev/null 2>&1 && break; sleep 2; done
cli getblockcount >/dev/null 2>&1 || die "node RPC not answering - check: journalctl -u $SERVICE -n 50"
echo "Node height: $(cli getblockcount)"

log "ckpool settings and service"
# ckpool insists on one valid pool address even in solo mode, where it is only
# used to check coinbase building; every block pays the finder's own address
# and miners with an invalid username are refused. Without it ckpool tries
# Bitcoin's donation addresses, finds them invalid on UVC and never starts.
# This one is provably unspendable (P2WSH of OP_RETURN), so nothing could go there.
CHECK_ADDRESS="uvc1qrz05qq6tu7senu06nzgkdrhr4dsyn7pd8rrghec0t9h2ktsc27msq2hr87"
grep -q '"isvalid": true' <<< "$(cli validateaddress "$CHECK_ADDRESS")" || die "check address not valid on this node"
umask 027
cat > "$CONF_FILE" <<EOF
{
"btcd" : [ { "url" : "127.0.0.1:9732", "auth" : "ckpool", "pass" : "$RPC_PASS", "notify" : false } ],
"serverurl" : [ "0.0.0.0:$PORT" ],
"btcaddress" : "$CHECK_ADDRESS",
"mindiff" : 1,
"startdiff" : 1024,
"donation" : 0,
"logdir" : "$LOG_DIR"
}
EOF
chown root:"$APP_USER" "$CONF_FILE"; chmod 640 "$CONF_FILE"

cat > /etc/systemd/system/ckpool.service <<EOF
[Unit]
Description=ckpool solo mining for UniVersalCoin (stratum port $PORT)
After=network.target $SERVICE.service
Wants=$SERVICE.service

[Service]
User=$APP_USER
Group=$APP_USER
ExecStart=/usr/local/bin/ckpool -B -k -c $CONF_FILE -s /run/ckpool/sock
RuntimeDirectory=ckpool
Restart=on-failure
RestartSec=10
LimitNOFILE=65536
NoNewPrivileges=true
ProtectSystem=full
PrivateTmp=true

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable -q ckpool
systemctl restart ckpool
ufw allow $PORT/tcp comment 'UVC solo mining (ckpool)' >/dev/null

log "Public pool status (https://universalcoin.org.uk/api/supply/pool.json)"
# Every minute, ckpool's own status file is copied to the website as JSON, so
# the health check (and anyone) can see the pool is alive and how many miners
# use it. No addresses or IPs are published: only counts and hashrates.
OUT_DIR=/var/www/uvc-supply
install -d -m 755 "$OUT_DIR"
cat > /usr/local/bin/uvc-pool-status <<'PYEOF'
#!/usr/bin/python3
import json, os, sys, time
src, dst = sys.argv[1], sys.argv[2]
out = {"stratum": "stratum+tcp://universalcoin.org.uk:3333", "updated": int(time.time())}
try:
    for line in open(src):
        line = line.strip()
        if line:
            out.update(json.loads(line))
    out["status"] = "up" if time.time() - out.get("lastupdate", 0) < 300 else "stale"
except (OSError, ValueError):
    out["status"] = "down"
tmp = dst + ".tmp"
with open(tmp, "w") as f:
    json.dump(out, f, indent=1)
os.chmod(tmp, 0o644)
os.replace(tmp, dst)
PYEOF
chmod 755 /usr/local/bin/uvc-pool-status
cat > /etc/systemd/system/uvc-pool-status.service <<UNIT
[Unit]
Description=Publish UVC solo pool status as JSON
[Service]
Type=oneshot
ExecStart=/usr/local/bin/uvc-pool-status $LOG_DIR/pool/pool.status $OUT_DIR/pool.json
UNIT
cat > /etc/systemd/system/uvc-pool-status.timer <<'UNIT'
[Unit]
Description=Publish UVC solo pool status every minute
[Timer]
OnBootSec=1min
OnUnitActiveSec=1min
[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload
systemctl enable --now uvc-pool-status.timer >/dev/null

log "Checking"
sleep 8
systemctl is-active -q ckpool || die "ckpool did not start - see: journalctl -u ckpool -n 50"
journalctl -u ckpool -n 20 --no-pager | grep -E "Connected to bitcoind|Mining solo|Network diff" || true
REPLY="$(printf '{"id":1,"method":"mining.subscribe","params":["check"]}\n' | timeout 10 bash -c "exec 3<>/dev/tcp/127.0.0.1/$PORT; cat >&3; head -1 <&3" 2>/dev/null || true)"
grep -q '"result"' <<<"$REPLY" || die "stratum port $PORT not answering - see: journalctl -u ckpool -n 50"
echo "Stratum answers on port $PORT."
cat <<EOF

Done. Point a miner at:
  Stratum URL: universalcoin.org.uk   Port: $PORT
  User: your UVC address (uvc1...)    Password: x
Watch it:  journalctl -u ckpool -f
EOF
