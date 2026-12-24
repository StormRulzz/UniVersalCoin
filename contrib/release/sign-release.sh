#!/usr/bin/env bash
# Sign a UniVersalCoin release.
#
#   contrib/release/sign-release.sh <folder with the release files>
#
# Writes SHA256SUMS (a checksum per file) and SHA256SUMS.asc (your signature
# over it) into that folder. gpg asks for your key's passphrase itself.
# Set UVC_SIGNING_KEY to pick a key if you have more than one.
export LC_ALL=C.UTF-8
set -euo pipefail

DIR="${1:?usage: sign-release.sh <release folder>}"
[ -d "$DIR" ] || { echo "not a folder: $DIR" >&2; exit 1; }
cd "$DIR"

mapfile -t FILES < <(find . -maxdepth 1 -type f ! -name 'SHA256SUMS*' -printf '%f\n' | LC_ALL=C sort)
[ "${#FILES[@]}" -gt 0 ] || { echo "no files to sign in $DIR" >&2; exit 1; }

sha256sum -- "${FILES[@]}" > SHA256SUMS
rm -f SHA256SUMS.asc
gpg ${UVC_SIGNING_KEY:+--local-user "$UVC_SIGNING_KEY"} --armor --detach-sign --output SHA256SUMS.asc SHA256SUMS

echo "Signed ${#FILES[@]} file(s):"
cat SHA256SUMS
gpg --verify SHA256SUMS.asc SHA256SUMS
