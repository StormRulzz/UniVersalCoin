#!/usr/bin/env bash
# Point the website and README download links at a new release, after its
# files are uploaded to /var/www/uvc-downloads/<version>/ on the server.
#
#   bash contrib/release/set-download-version.sh v1.3.0
#
# Then commit, push, and on the server: git pull && sudo bash contrib/explorer/nginx-site.sh

export LC_ALL=C.UTF-8
set -euo pipefail
NEW="${1:-}"
[[ "$NEW" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "usage: set-download-version.sh vX.Y.Z" >&2; exit 2; }
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FILES=("$ROOT/contrib/website/index.html" "$ROOT/README.md")
OLD="$(grep -oE '/downloads/v[0-9]+\.[0-9]+\.[0-9]+/' "$ROOT/contrib/website/index.html" | head -1 | cut -d/ -f3)"
[ -n "$OLD" ] || { echo "no current version found in index.html" >&2; exit 1; }
[ "$OLD" != "$NEW" ] || { echo "already at $NEW"; exit 0; }
for f in "${FILES[@]}"; do
  sed -i "s/$OLD/$NEW/g" "$f"
done
sed -i "s/^## $NEW (not yet released)/## $NEW ($(date -u '+%-d %b %Y'))/" "$ROOT/doc/uvc-release-notes.md"
echo "Download links: $OLD -> $NEW in index.html and README.md"
grep -n "$NEW" "${FILES[@]}" | head
