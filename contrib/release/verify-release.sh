#!/usr/bin/env bash
# Check a downloaded UniVersalCoin release.
#
#   contrib/release/verify-release.sh <folder with the downloads, SHA256SUMS and SHA256SUMS.asc>
#
# 1. The signature must be good and made by the key in contrib/release/release-key.asc.
# 2. Every downloaded file listed in SHA256SUMS must match its checksum.
export LC_ALL=C.UTF-8
set -euo pipefail

DIR="${1:?usage: verify-release.sh <download folder>}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KEY="$HERE/release-key.asc"
[ -f "$KEY" ] || { echo "release-key.asc not found next to this script" >&2; exit 1; }

GNUPGHOME="$(mktemp -d)"; export GNUPGHOME
trap 'rm -rf "$GNUPGHOME"' EXIT
gpg --quiet --import "$KEY"
FPR="$(gpg --with-colons --fingerprint | awk -F: '$1=="fpr"{print $10; exit}')"

cd "$DIR"
STATUS="$(gpg --status-fd 1 --verify SHA256SUMS.asc SHA256SUMS 2>/dev/null || true)"
if ! grep -q "^\[GNUPG:\] VALIDSIG $FPR " <<<"$STATUS"; then
  echo "BAD: SHA256SUMS is not signed by the UniVersalCoin release key ($FPR)" >&2
  exit 1
fi
echo "Signature OK (key $FPR)"
sha256sum --check --ignore-missing SHA256SUMS
