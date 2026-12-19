#!/usr/bin/env bash
# Publishes UniVersalCoin supply figures at /api/supply/ (total, circulating,
# max, supply.json), refreshed every 10 minutes from the mainnet node.
# Called by setup-explorer.sh for mainnet; safe to run on its own:
#   sudo bash contrib/explorer/setup-supply.sh
export LC_ALL=C.UTF-8
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "run with sudo" >&2; exit 1; }
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NODE_USER=universalcoin
CONF=/etc/universalcoin/mainnet.conf
DATA_DIR=/var/lib/universalcoin-main
OUT=/var/www/uvc-supply
SCRIPT=/usr/local/lib/uvc/uvc-supply.py

install -d -m 755 -o "$NODE_USER" -g "$NODE_USER" "$OUT"
install -D -m 755 "$HERE/uvc-supply.py" "$SCRIPT"

cat > /etc/systemd/system/uvc-supply.service <<EOF
[Unit]
Description=UniVersalCoin supply figures for /api/supply/
After=universalcoind-main.service

[Service]
Type=oneshot
User=$NODE_USER
ExecStart=/usr/bin/python3 $SCRIPT $OUT /usr/local/bin/universalcoin-cli -conf=$CONF -datadir=$DATA_DIR
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=$OUT
PrivateTmp=true
EOF

cat > /etc/systemd/system/uvc-supply.timer <<'EOF'
[Unit]
Description=Refresh UniVersalCoin supply figures every 10 minutes

[Timer]
OnBootSec=2min
OnUnitActiveSec=10min

[Install]
WantedBy=timers.target
EOF

systemctl daemon-reload
systemctl enable --now uvc-supply.timer >/dev/null
systemctl start uvc-supply.service
printf 'Supply: total %s, circulating %s\n' "$(cat "$OUT/total")" "$(cat "$OUT/circulating")"
