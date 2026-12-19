#!/usr/bin/env bash
# Run a UniVersalCoin MAINNET seed node next to the testnet one on a server
# prepared with seed-setup.sh and build-node.sh.
#
#   sudo bash contrib/seed/add-mainnet.sh
#
# Separate config (/etc/universalcoin/mainnet.conf), data folder
# (/var/lib/universalcoin-main) and systemd service (universalcoind-main).
# Relays only: no wallet, no mining. Safe to run again.
export LC_ALL=C.UTF-8
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "run with sudo" >&2; exit 1; }
NODE_USER=universalcoin
CONF=/etc/universalcoin/mainnet.conf
DATA_DIR=/var/lib/universalcoin-main
BIN=/usr/local/bin/universalcoind
[ -x "$BIN" ] || { echo "$BIN missing - run contrib/seed/build-node.sh first" >&2; exit 1; }
id -u "$NODE_USER" >/dev/null 2>&1 || { echo "user $NODE_USER missing - run seed-setup.sh first" >&2; exit 1; }

install -d -m 750 -o "$NODE_USER" -g "$NODE_USER" "$DATA_DIR"
if [ ! -f "$CONF" ]; then
  cat > "$CONF" <<'EOF'
# UniVersalCoin mainnet seed node
listen=1
server=1
disablewallet=1
maxconnections=125
EOF
  chown root:"$NODE_USER" "$CONF"
  chmod 640 "$CONF"
fi

cat > /etc/systemd/system/universalcoind-main.service <<EOF
[Unit]
Description=UniVersalCoin daemon (mainnet seed node)
After=network-online.target
Wants=network-online.target

[Service]
ExecStart=$BIN -conf=$CONF -datadir=$DATA_DIR -startupnotify='systemd-notify --ready' -shutdownnotify='systemd-notify --stopping'
Type=notify
NotifyAccess=all
User=$NODE_USER
Group=$NODE_USER
Restart=on-failure
TimeoutStartSec=infinity
TimeoutStopSec=600

# Hardening
UMask=0027
NoNewPrivileges=true
PrivateTmp=true
PrivateDevices=true
ProtectSystem=full
ProtectHome=true
ProtectKernelTunables=true
ProtectKernelModules=true
ProtectControlGroups=true
RestrictSUIDSGID=true
MemoryDenyWriteExecute=true
LockPersonality=true

[Install]
WantedBy=multi-user.target
EOF

ufw allow 9733/tcp comment 'UniVersalCoin mainnet P2P' >/dev/null
systemctl daemon-reload
systemctl enable -q universalcoind-main
systemctl restart universalcoind-main

CLI="sudo -u $NODE_USER /usr/local/bin/universalcoin-cli -conf=$CONF -datadir=$DATA_DIR"
for _ in $(seq 1 30); do $CLI getblockcount >/dev/null 2>&1 && break; sleep 2; done
echo "mainnet genesis: $($CLI getblockhash 0)"
echo "mainnet height:  $($CLI getblockcount)"
echo "Check it later with:"
echo "  sudo -u $NODE_USER universalcoin-cli -conf=$CONF -datadir=$DATA_DIR getblockchaininfo"
