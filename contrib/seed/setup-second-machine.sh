#!/usr/bin/env bash
# One-command setup of a second UniVersalCoin machine on fresh Ubuntu
# (24.04 / 26.04): a cheap VPS at another provider, or a home mini PC.
# It becomes a second mainnet seed and (optionally) a second ElectrumX server,
# so UVC no longer depends on the one OVH server.
#
# On the new machine, as root (or with sudo):
#   curl -fsSLO https://raw.githubusercontent.com/StormRulzz/UniVersalCoin/main/contrib/seed/setup-second-machine.sh
#   sudo bash setup-second-machine.sh                       # seed node only
#   sudo bash setup-second-machine.sh electrum3.universalcoin.org.uk   # + ElectrumX
#
# Before the ElectrumX part: add a DNS A record (DNS only) for that name in
# Cloudflare pointing at THIS machine's public IP.
#
# Home mini PC: forward these ports on your router to the mini PC:
#   9733 (UVC network), 80 (certificate check), 50001, 50002, 50004 (ElectrumX).
# Your home IP becomes public, and if it changes the DNS record must follow.
#
# WARNING: this hardens SSH like the OVH server: only user "uvc" with the
# UniVersalCoin SSH key can log in, passwords are turned off. Make sure you
# can log in with that key (from your PC: ssh uvc@<this machine>) before you
# close your current session.
#
# Takes 20-40 minutes (most of it compiling). Run it inside tmux so a dropped
# connection doesn't stop it:  tmux new -s uvc
# Safe to run again.

export LC_ALL=C.UTF-8
set -euo pipefail

EX_HOST="${1:-}"
REPO="https://github.com/StormRulzz/UniVersalCoin.git"
RAW="https://raw.githubusercontent.com/StormRulzz/UniVersalCoin/main"
ADMIN_USER="uvc"
SRC="/home/$ADMIN_USER/UniVersalCoin"

log() { printf '\n######## %s\n' "$*"; }
die() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "run with sudo"
if [ -n "$EX_HOST" ] && ! [[ "$EX_HOST" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$ ]]; then
  die "usage: setup-second-machine.sh [electrumX host name]"
fi

log "1/4 Base setup: admin user, SSH hardening, firewall, updates"
curl -fsSL -o /root/seed-setup.sh "$RAW/contrib/seed/seed-setup.sh"
bash /root/seed-setup.sh

log "2/4 Source code"
apt-get -y -q install git tmux >/dev/null
if [ -d "$SRC/.git" ]; then
  sudo -H -u "$ADMIN_USER" git -C "$SRC" pull -q
else
  sudo -H -u "$ADMIN_USER" git clone -q "$REPO" "$SRC"
fi

log "3/4 Build and install the node (the long part)"
sudo -H -u "$ADMIN_USER" bash "$SRC/contrib/seed/build-node.sh"

log "3/4 Mainnet seed service"
bash "$SRC/contrib/seed/add-mainnet.sh"

if [ -n "$EX_HOST" ]; then
  log "4/4 ElectrumX for $EX_HOST"
  bash "$SRC/contrib/electrumx/setup-electrumx.sh" "$EX_HOST"
else
  log "4/4 ElectrumX skipped (no host name given)"
fi

IP4="$(curl -4 -fsS -m 10 https://api.ipify.org 2>/dev/null || hostname -I | awk '{print $1}')"
cat <<EOF

Done. This machine runs a UniVersalCoin mainnet seed${EX_HOST:+ and ElectrumX at $EX_HOST}.
Public IPv4 (as seen from outside): $IP4

Next steps (tell Claude, it will help):
  1. Cloudflare DNS: add a second A record for "seed" pointing at $IP4 (DNS only),
     so the DNS seed hands out both servers.
  2. Code: add $IP4:9733 to the fixed seed list for the next wallet release.
  3. If this machine replaces electrum2 on the OVH server: point electrum2's DNS
     record here (or use the name you gave), update contrib/komodo/electrums/UVC,
     then stop the OVH copy:  sudo systemctl disable --now electrumx2
EOF
