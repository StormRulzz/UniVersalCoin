#!/usr/bin/env bash
# Build signed UniVersalCoin downloads for Linux and Windows (run on your PC,
# in Ubuntu/WSL, where your release key is).
#
#   bash contrib/release/build-binaries.sh <release name> [git commit or tag, default: main]
#   e.g. bash contrib/release/build-binaries.sh v1.0.0
#
# Takes a fresh copy of the code from GitHub and builds the wallet app
# (universalcoin-qt) and the command-line programs (universalcoind,
# universalcoin-cli, universalcoin-wallet, universalcoin-tx, universalcoin-util):
#   universalcoin-<name>-win64-setup.exe           (Windows installer)
#   universalcoin-<name>-win64.zip                 (Windows, no install)
#   universalcoin-<name>-x86_64-linux-gnu.tar.gz   (64-bit Linux)
# plus the source (universalcoin-<name>.tar.gz) and COMMIT.txt, then signs
# everything with your key (SHA256SUMS + SHA256SUMS.asc).
#
# Libraries come from the project's depends system (fixed versions, checked
# against known hashes) and are linked in, so the downloads run without
# installing anything else. The first run takes a while (Qt for the wallet
# app is the slow part, about an hour); later runs reuse the built libraries
# in ~/.cache/uvc-depends. UVC_NO_GUI=1 skips the wallet app.
#
# Output goes to your Windows Downloads\uvc-releases\<name> folder when run in
# WSL, otherwise to ~/uvc-releases/<name>.
# For testing: UVC_SRC=<existing checkout> builds that instead of cloning,
# and UVC_NO_SIGN=1 skips signing.
export LC_ALL=C.UTF-8
set -euo pipefail

NAME="${1:?usage: build-binaries.sh <release name> [commit]}"
REF="${2:-main}"
REPO="https://github.com/StormRulzz/UniVersalCoin.git"
read -r -a HOSTS <<< "${UVC_HOSTS:-x86_64-pc-linux-gnu x86_64-w64-mingw32}"
DEPENDS_OPTS=(NO_ZMQ=1 NO_USDT=1 NO_IPC=1)
GUI=ON; QT_TARGET=bitcoin-qt
if [ -n "${UVC_NO_GUI:-}" ]; then DEPENDS_OPTS+=(NO_QT=1); GUI=OFF; QT_TARGET=; fi
CACHE="${UVC_DEPENDS_CACHE:-$HOME/.cache/uvc-depends}"
JOBS="$(nproc)"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[[ "$NAME" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "release name may use letters, digits, . _ - only" >&2; exit 1; }
log() { printf '\n==> %s\n' "$*"; }

if [ -z "${OUT_BASE:-}" ] && command -v cmd.exe >/dev/null 2>&1; then
  WINHOME="$(cmd.exe /c 'echo %USERPROFILE%' 2>/dev/null | tr -d '\r')"
  OUT_BASE="$(wslpath "$WINHOME")/Downloads/uvc-releases"
fi
OUT="${OUT_BASE:-$HOME/uvc-releases}/$NAME"
[ ! -e "$OUT" ] || { echo "$OUT already exists - pick a new release name" >&2; exit 1; }

NEED=()
for p in build-essential cmake pkgconf python3 curl patch xz-utils zip bison ninja-build nsis g++-mingw-w64-x86-64-posix binutils-mingw-w64-x86-64; do
  dpkg -s "$p" >/dev/null 2>&1 || NEED+=("$p")
done
if [ "${#NEED[@]}" -gt 0 ]; then
  log "Installing build tools: ${NEED[*]} (asks for your Ubuntu password)"
  sudo apt-get update -q
  sudo DEBIAN_FRONTEND=noninteractive apt-get -y -q install "${NEED[@]}"
fi

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
if [ -n "${UVC_SRC:-}" ]; then
  log "Using local checkout $UVC_SRC ($REF)"
  git clone -q "$UVC_SRC" "$WORK/src"
else
  log "Fetching $REF from $REPO"
  git clone -q "$REPO" "$WORK/src"
fi
SRC="$WORK/src"
git -C "$SRC" checkout -q "$REF"
COMMIT="$(git -C "$SRC" rev-parse HEAD)"
DATE="$(git -C "$SRC" log -1 --format=%cs)"
SOURCE_DATE_EPOCH="$(git -C "$SRC" log -1 --format=%ct)"
export SOURCE_DATE_EPOCH

mkdir -p "$CACHE/sources" "$CACHE/built"
for HOST in "${HOSTS[@]}"; do
  log "Libraries for $HOST"
  make -C "$SRC/depends" -j"$JOBS" HOST="$HOST" "${DEPENDS_OPTS[@]}" \
    SOURCES_PATH="$CACHE/sources" BASE_CACHE="$CACHE/built"

  log "Building UniVersalCoin for $HOST with $JOBS cores"
  # Qt remembers where its build tools were first made, which may have been an
  # earlier (deleted) temporary folder, so always point it at this one.
  # Linux: link the C++ runtime in, so only the system C library is needed.
  case "$HOST" in *linux*) LDX="-static-libstdc++ -static-libgcc" ;; *) LDX= ;; esac
  cmake -S "$SRC" -B "$WORK/build-$HOST" --toolchain "$SRC/depends/$HOST/toolchain.cmake" \
    -DBUILD_GUI=$GUI -DBUILD_TESTS=OFF -DBUILD_TX=ON -DBUILD_UTIL=ON -DBUILD_WALLET_TOOL=ON -DBUILD_BENCH=OFF -DBUILD_FUZZ_BINARY=OFF \
    -DWITH_ZMQ=OFF -DENABLE_IPC=OFF -DWITH_USDT=OFF -DREDUCE_EXPORTS=ON \
    ${LDX:+-DCMAKE_EXE_LINKER_FLAGS="$LDX"} \
    -DQT_HOST_PATH="$SRC/depends/$HOST/native" >/dev/null
  cmake --build "$WORK/build-$HOST" -j"$JOBS" \
    --target bitcoind bitcoin-cli bitcoin-tx bitcoin-wallet bitcoin-util $QT_TARGET

  case "$HOST" in
    *mingw32) PKG="universalcoin-$NAME-win64"; EXE=.exe; STRIP="$HOST-strip" ;;
    *)        PKG="universalcoin-$NAME-x86_64-linux-gnu"; EXE=; STRIP="strip" ;;
  esac
  D="$WORK/pkg/$PKG"
  mkdir -p "$D/bin"
  PROGS="universalcoind universalcoin-cli universalcoin-tx universalcoin-wallet universalcoin-util"
  [ "$GUI" = OFF ] || PROGS="universalcoin-qt $PROGS"
  for b in $PROGS; do
    install -m 755 "$WORK/build-$HOST/bin/$b$EXE" "$D/bin/"
    "$STRIP" "$D/bin/$b$EXE"
  done
  cp "$SRC/COPYING" "$D/COPYING.txt"
  cp "$SRC/README.md" "$D/README.md"
  cp "$HERE/download-readme.txt" "$D/README-FIRST.txt"
  cp "$SRC/share/examples/universalcoin.conf" "$D/universalcoin.conf"
  printf 'UniVersalCoin %s for %s\ncommit %s (%s)\n%s\n' "$NAME" "$HOST" "$COMMIT" "$DATE" "$REPO" > "$D/COMMIT.txt"
  if [ -z "$EXE" ]; then
    GLIBC="$(objdump -T "$D/bin/universalcoind" | grep -o 'GLIBC_[0-9.]*' | sort -Vu | tail -1 | cut -d_ -f2)"
    printf '\nNeeds Linux with glibc %s or newer (check with: ldd --version).\n' "$GLIBC" >> "$D/README-FIRST.txt"
  fi
  if [ -n "$EXE" ]; then
    for f in "$D"/*.txt "$D"/*.md "$D"/*.conf; do sed -i 's/$/\r/' "$f"; done
  fi
  # Fixed file times and order so the same commit packs the same way.
  find "$D" -exec touch -h -d "@$SOURCE_DATE_EPOCH" {} +

  if [ -n "$EXE" ] && [ "$GUI" = ON ]; then
    log "Windows installer"
    R="$WORK/build-$HOST/release"
    mkdir -p "$R"
    for b in $PROGS; do cp "$D/bin/$b$EXE" "$R/"; done
    ( cd "$WORK/build-$HOST" && cmake -D BIN_DIR=release -D LIBEXEC_DIR=release -P GenerateWindowsInstaller.cmake )
    INSTALLER="$WORK/build-$HOST/universalcoin-win64-setup.exe"
    [ -f "$INSTALLER" ] || { echo "installer not made" >&2; exit 1; }
  fi
done

mkdir -p "$OUT"
log "Packing"
( cd "$WORK/pkg"
  L="universalcoin-$NAME-x86_64-linux-gnu"
  [ ! -d "$L" ] || tar --sort=name --owner=0 --group=0 --numeric-owner --mtime="@$SOURCE_DATE_EPOCH" \
    -cf - "$L" | gzip -9n > "$OUT/$L.tar.gz"
  W="universalcoin-$NAME-win64"
  [ ! -d "$W" ] || find "$W" -print | LC_ALL=C sort | TZ=UTC zip -X -q -9 "$OUT/$W.zip" -@ )
[ -z "${INSTALLER:-}" ] || cp "$INSTALLER" "$OUT/universalcoin-$NAME-win64-setup.exe"
git -C "$SRC" archive --format=tar.gz --prefix="universalcoin-$NAME/" -o "$OUT/universalcoin-$NAME.tar.gz" "$COMMIT"
printf 'UniVersalCoin release %s\ncommit %s (%s)\n%s\n' "$NAME" "$COMMIT" "$DATE" "$REPO" > "$OUT/COMMIT.txt"
ls -l "$OUT"

if [ -z "${UVC_NO_SIGN:-}" ]; then
  log "Build finished - ready to sign"
  # Wait for you here, so gpg's passphrase prompt doesn't time out while
  # nobody is at the computer.
  if [ -t 0 ]; then
    printf '\a'
    read -r -p "Press Enter when you are ready to type your signing key passphrase... " _
  fi
  bash "$HERE/sign-release.sh" "$OUT"
fi

echo
echo "Release ready in: $OUT"
echo "Upload it from PowerShell:"
echo "  ssh uvc@141.227.189.35 mkdir -p /var/www/uvc-downloads/$NAME"
printf '%s\n' "  scp \$HOME\\Downloads\\uvc-releases\\$NAME\\* uvc@141.227.189.35:/var/www/uvc-downloads/$NAME/"
