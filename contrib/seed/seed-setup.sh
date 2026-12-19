#!/usr/bin/env bash
# UniVersalCoin seed node setup for a fresh Ubuntu server (24.04 / 26.04).
#
# Use it either way:
#   * DigitalOcean / Contabo: paste the whole file into "user data" /
#     "cloud-init" when creating the server. It runs once at first boot.
#   * Any server: log in, then:  sudo bash seed-setup.sh
#
# What it does:
#   - creates admin user "uvc" that logs in ONLY with the SSH key below
#   - turns off root login and password logins
#   - firewall: only SSH + UniVersalCoin P2P ports are open
#   - automatic security updates + fail2ban against SSH brute force
#   - a locked-down "universalcoin" system user and systemd service
#     (the service starts once /usr/local/bin/universalcoind is installed)
#
# Seed nodes relay blocks and transactions only. They never mine.
export LC_ALL=C.UTF-8
set -euo pipefail

ADMIN_USER="uvc"
ADMIN_PUBKEY="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHccQg0WPFxZlsgLreOTDLVKKoaHBnv34czsPaeq7G9c uvc-seed"
NODE_USER="universalcoin"
DATA_DIR="/var/lib/universalcoin"
CONF_DIR="/etc/universalcoin"
P2P_MAIN=9733
P2P_TEST=19733

export DEBIAN_FRONTEND=noninteractive
log() { echo "[uvc-setup] $*"; }

if [ "$(id -u)" -ne 0 ]; then echo "Run as root (sudo bash $0)"; exit 1; fi

log "Updating system packages"
apt-get update -q
apt-get -y -q -o Dpkg::Options::=--force-confold upgrade
apt-get -y -q install ufw fail2ban unattended-upgrades ca-certificates

log "Creating admin user '$ADMIN_USER' (SSH key only)"
if ! id -u "$ADMIN_USER" >/dev/null 2>&1; then
  adduser --disabled-password --gecos "" "$ADMIN_USER"
fi
usermod -aG sudo "$ADMIN_USER"
echo "$ADMIN_USER ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/90-uvc-admin
chmod 440 /etc/sudoers.d/90-uvc-admin
install -d -m 700 -o "$ADMIN_USER" -g "$ADMIN_USER" "/home/$ADMIN_USER/.ssh"
echo "$ADMIN_PUBKEY" > "/home/$ADMIN_USER/.ssh/authorized_keys"
chown "$ADMIN_USER:$ADMIN_USER" "/home/$ADMIN_USER/.ssh/authorized_keys"
chmod 600 "/home/$ADMIN_USER/.ssh/authorized_keys"

log "Hardening SSH: no root, no passwords, only '$ADMIN_USER'"
cat > /etc/ssh/sshd_config.d/99-uvc-hardening.conf <<EOF
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
AuthenticationMethods publickey
AllowUsers $ADMIN_USER
MaxAuthTries 3
X11Forwarding no
EOF
sshd -t
systemctl reload ssh 2>/dev/null || systemctl reload sshd

log "Firewall: SSH + P2P $P2P_MAIN (mainnet) and $P2P_TEST (testnet)"
ufw default deny incoming
ufw default allow outgoing
ufw allow OpenSSH
ufw allow "$P2P_MAIN/tcp" comment 'UniVersalCoin mainnet P2P'
ufw allow "$P2P_TEST/tcp" comment 'UniVersalCoin testnet P2P'
ufw --force enable

log "Automatic security updates"
cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
EOF
systemctl enable --now unattended-upgrades

log "fail2ban for SSH"
cat > /etc/fail2ban/jail.d/uvc-sshd.local <<'EOF'
[sshd]
enabled = true
maxretry = 5
bantime = 1h
EOF
systemctl enable fail2ban
systemctl restart fail2ban

log "Node user, data dir and config"
if ! id -u "$NODE_USER" >/dev/null 2>&1; then
  adduser --system --group --home "$DATA_DIR" --no-create-home "$NODE_USER"
fi
install -d -m 710 -o "$NODE_USER" -g "$NODE_USER" "$DATA_DIR"
install -d -m 750 -o root -g "$NODE_USER" "$CONF_DIR"
if [ ! -f "$CONF_DIR/universalcoin.conf" ]; then
  cat > "$CONF_DIR/universalcoin.conf" <<'EOF'
# UniVersalCoin seed node. Public testnet first; switch to mainnet at launch
# by removing the next line.
testnet=1
listen=1
server=1
# RPC listens on localhost only by default (cookie auth, no passwords in files)
# Seed node: relay, never mine, no wallet
disablewallet=1
maxconnections=125
EOF
  chown root:"$NODE_USER" "$CONF_DIR/universalcoin.conf"
  chmod 640 "$CONF_DIR/universalcoin.conf"
fi

log "systemd service"
cat > /etc/systemd/system/universalcoind.service <<EOF
[Unit]
Description=UniVersalCoin daemon (seed node)
After=network-online.target
Wants=network-online.target

[Service]
ExecStart=/usr/local/bin/universalcoind -conf=$CONF_DIR/universalcoin.conf -datadir=$DATA_DIR -startupnotify='systemd-notify --ready' -shutdownnotify='systemd-notify --stopping'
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
systemctl daemon-reload
if [ -x /usr/local/bin/universalcoind ]; then
  systemctl enable --now universalcoind
  log "universalcoind started"
else
  systemctl enable universalcoind
  log "universalcoind not installed yet; service will start once it is"
fi

log "Done. Log in from your PC with:  ssh $ADMIN_USER@<server-ip>"
