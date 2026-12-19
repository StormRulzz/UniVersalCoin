#!/usr/bin/env bash
# Writes the nginx site for the UniVersalCoin explorer and downloads, then reloads nginx.
# Called by setup-explorer.sh and setup-https.sh; safe to run on its own:
#   sudo bash contrib/explorer/nginx-site.sh
#
# - Homepage: / from /var/www/uvc-site (copied from contrib/website); without
#   it, / goes to the explorer
# - Explorer: /explorer/, proxied from 127.0.0.1:3002; old explorer links
#   (/block/..., /tx/...) redirect there
# - Supply figures for listing sites: /api/supply/ from /var/www/uvc-supply
# - Downloads: /downloads/ from /var/www/uvc-downloads (upload with scp as user uvc)
# - HTTPS: used automatically once /etc/uvc-explorer/domain names a domain that has a
#   Let's Encrypt certificate (see setup-https.sh); plain HTTP then redirects to it.
export LC_ALL=C.UTF-8
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "run with sudo" >&2; exit 1; }

LOCAL_PORT=3002
DOWNLOADS=/var/www/uvc-downloads
SITE_DIR=/var/www/uvc-site
SUPPLY=/var/www/uvc-supply
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ACME=/var/www/letsencrypt
DOMAIN="$(cat /etc/uvc-explorer/domain 2>/dev/null || true)"
CERT_DIR="/etc/letsencrypt/live/$DOMAIN"

install -d -m 755 -o uvc -g uvc "$DOWNLOADS"
install -d -m 755 "$ACME"
install -d -m 755 "$SUPPLY"
if [ -f "$HERE/../website/index.html" ]; then
  rm -rf "$SITE_DIR"
  cp -r "$HERE/../website" "$SITE_DIR"
  chmod -R a+rX "$SITE_DIR"
fi

cat > /etc/nginx/conf.d/uvc-ratelimit.conf <<'EOF'
limit_req_zone $binary_remote_addr zone=uvcexp:10m rate=10r/s;
EOF

locations() {
  cat <<EOF
    location = / {
        root $SITE_DIR;
        try_files /index.html @explorer_home;
    }
    location @explorer_home { return 302 /explorer/; }
    location /site/ { alias $SITE_DIR/; }

    location /api/supply/ {
        alias $SUPPLY/;
        types { application/json json; }
        default_type text/plain;
    }

    # Old explorer addresses (/block/..., /tx/...) moved under /explorer/.
    location / { return 301 /explorer\$request_uri; }

    location /explorer/ {
        limit_req zone=uvcexp burst=40 nodelay;
        proxy_pass http://127.0.0.1:$LOCAL_PORT;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_read_timeout 60s;
    }

    location /downloads/ {
        alias $DOWNLOADS/;
        autoindex on;
        autoindex_exact_size off;
    }
EOF
}

SITE=/etc/nginx/sites-available/uvc-explorer
if [ -n "$DOMAIN" ] && [ -f "$CERT_DIR/fullchain.pem" ]; then
  MODE="HTTPS for $DOMAIN"
  {
    cat <<EOF
server {
    listen 80 default_server;
    listen [::]:80 default_server;
    server_name _;
    server_tokens off;

    location /.well-known/acme-challenge/ { root $ACME; }
    location / { return 301 https://$DOMAIN\$request_uri; }
}

server {
    listen 443 ssl default_server;
    listen [::]:443 ssl default_server;
    server_name $DOMAIN;
    server_tokens off;

    ssl_certificate     $CERT_DIR/fullchain.pem;
    ssl_certificate_key $CERT_DIR/privkey.pem;
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_prefer_server_ciphers off;
    ssl_session_cache shared:SSL:10m;
    add_header Strict-Transport-Security "max-age=31536000" always;
    add_header X-Content-Type-Options nosniff always;

EOF
    locations
    echo "}"
  } > "$SITE"
  ufw allow 443/tcp comment 'UniVersalCoin explorer (HTTPS)' >/dev/null
else
  MODE="HTTP only"
  {
    cat <<EOF
server {
    listen 80 default_server;
    listen [::]:80 default_server;
    server_name _;
    server_tokens off;
    add_header X-Content-Type-Options nosniff always;

    location /.well-known/acme-challenge/ { root $ACME; }

EOF
    locations
    echo "}"
  } > "$SITE"
fi

rm -f /etc/nginx/sites-enabled/default
ln -sf "$SITE" /etc/nginx/sites-enabled/uvc-explorer
nginx -t
systemctl enable -q nginx
systemctl reload nginx || systemctl restart nginx
ufw allow 80/tcp comment 'UniVersalCoin explorer (HTTP)' >/dev/null
echo "nginx: $MODE; downloads served from $DOWNLOADS"
