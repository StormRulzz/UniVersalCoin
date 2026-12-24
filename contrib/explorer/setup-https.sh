#!/usr/bin/env bash
# Turn on HTTPS for the explorer once your domain points at this server.
#
#   sudo bash contrib/explorer/setup-https.sh <domain> [email for expiry notices]
#   e.g. sudo bash contrib/explorer/setup-https.sh universalcoin.org
#
# Before running: at your domain registrar, add an A record for the domain
# pointing to this server's IPv4 address (and an AAAA record for its IPv6).
# Running this requests a free Let's Encrypt certificate, which means you
# accept the Let's Encrypt Subscriber Agreement (letsencrypt.org/repository).
# Certificates renew automatically.
export LC_ALL=C.UTF-8
set -euo pipefail

DOMAIN="${1:?usage: setup-https.sh <domain> [email]}"
EMAIL="${2:-}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

[ "$(id -u)" -eq 0 ] || { echo "run with sudo" >&2; exit 1; }
[[ "$DOMAIN" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$ ]] \
  || { echo "'$DOMAIN' is not a valid lowercase domain name" >&2; exit 1; }

export DEBIAN_FRONTEND=noninteractive
apt-get -q update
apt-get -y -q install certbot dnsutils

MY_IPS="$(hostname -I)"
# Ask public resolvers (what Let's Encrypt sees); the server's own resolver
# may still cache "no such domain" from before the domain was registered.
DNS_IP=""
for r in 1.1.1.1 8.8.8.8 ""; do
  DNS_IP="$(dig +short +time=5 +tries=2 A "$DOMAIN" ${r:+@$r} | grep -E '^[0-9.]+$' | tail -1 || true)"
  [ -n "$DNS_IP" ] && break
done
if [ -z "$DNS_IP" ] || ! grep -qw -- "$DNS_IP" <<<"$MY_IPS"; then
  echo "DNS for $DOMAIN points to '${DNS_IP:-nothing}', not to this server ($MY_IPS)." >&2
  echo "Add the A record at your registrar, wait a few minutes, then run this again." >&2
  exit 1
fi
echo "DNS OK: $DOMAIN -> $DNS_IP"

# Serve the HTTP challenge first (plain HTTP site), then request the certificate.
install -d -m 750 /etc/uvc-explorer
rm -f /etc/uvc-explorer/domain
bash "$HERE/nginx-site.sh"

if [ -n "$EMAIL" ]; then CONTACT=(--email "$EMAIL"); else CONTACT=(--register-unsafely-without-email); fi
certbot certonly --webroot -w /var/www/letsencrypt -d "$DOMAIN" \
  --non-interactive --agree-tos "${CONTACT[@]}" \
  --deploy-hook "systemctl reload nginx"

echo "$DOMAIN" > /etc/uvc-explorer/domain
bash "$HERE/nginx-site.sh"

code="$(curl -s -o /dev/null -w '%{http_code}' "https://$DOMAIN/" || true)"
echo "https://$DOMAIN/ answers HTTP $code"
[ "$code" = 200 ] || { echo "HTTPS check failed - see: sudo nginx -t; journalctl -u nginx -n 30" >&2; exit 1; }
echo "Done. Homepage: https://$DOMAIN/  Explorer: https://$DOMAIN/explorer/  downloads: https://$DOMAIN/downloads/"
