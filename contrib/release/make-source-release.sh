#!/usr/bin/env bash
# Make a signed source release of UniVersalCoin (run on your PC, in Ubuntu/WSL,
# where your release key is).
#
#   bash make-source-release.sh <release name> [git commit or tag, default: main]
#   e.g. bash make-source-release.sh testnet-1
#
# Takes a fresh copy of the code from GitHub, packs it as
# universalcoin-<name>.tar.gz, records the exact commit in COMMIT.txt, and signs
# both with your key (SHA256SUMS + SHA256SUMS.asc).
# Output goes to your Windows Downloads\uvc-releases\<name> folder when run in
# WSL, otherwise to ~/uvc-releases/<name>.
export LC_ALL=C.UTF-8
set -euo pipefail

NAME="${1:?usage: make-source-release.sh <release name> [commit]}"
REF="${2:-main}"
REPO="https://github.com/StormRulzz/UniVersalCoin.git"
[[ "$NAME" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "release name may use letters, digits, . _ - only" >&2; exit 1; }

if [ -z "${OUT_BASE:-}" ] && command -v cmd.exe >/dev/null 2>&1; then
  WINHOME="$(cmd.exe /c 'echo %USERPROFILE%' 2>/dev/null | tr -d '\r')"
  OUT_BASE="$(wslpath "$WINHOME")/Downloads/uvc-releases"
fi
OUT="${OUT_BASE:-$HOME/uvc-releases}/$NAME"
[ ! -e "$OUT" ] || { echo "$OUT already exists - pick a new release name" >&2; exit 1; }

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
echo "==> Fetching $REF from $REPO"
git clone -q "$REPO" "$WORK/src"
git -C "$WORK/src" checkout -q "$REF"
COMMIT="$(git -C "$WORK/src" rev-parse HEAD)"
DATE="$(git -C "$WORK/src" log -1 --format=%cs)"

mkdir -p "$OUT"
echo "==> Packing universalcoin-$NAME.tar.gz (commit $COMMIT)"
git -C "$WORK/src" archive --format=tar.gz --prefix="universalcoin-$NAME/" \
  -o "$OUT/universalcoin-$NAME.tar.gz" "$COMMIT"
printf 'UniVersalCoin source release %s\ncommit %s (%s)\n%s\n' "$NAME" "$COMMIT" "$DATE" "$REPO" > "$OUT/COMMIT.txt"

echo "==> Signing (gpg will ask for your key passphrase)"
bash "$(dirname "${BASH_SOURCE[0]}")/sign-release.sh" "$OUT"

echo
echo "Release ready in: $OUT"
echo "Upload it from PowerShell:"
echo "  ssh uvc@141.227.189.35 mkdir -p /var/www/uvc-downloads/$NAME"
printf '%s\n' "  scp \$HOME\\Downloads\\uvc-releases\\$NAME\\* uvc@141.227.189.35:/var/www/uvc-downloads/$NAME/"
