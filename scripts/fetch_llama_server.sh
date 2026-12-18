#!/usr/bin/env bash
# Yerel asistanın çalıştırdığı llama-server'ı llama.cpp'nin resmi GitHub
# sürümünden indirir, SHA-256 özetini doğrular ve açar.
#
#   ./scripts/fetch_llama_server.sh            # build/llama/<sürüm>/ içine
#
# Çıktı klasöründe llama-server ve yanındaki .dylib dosyaları bulunur; DMG
# betiği bunları uygulamanın Contents/Resources/llama klasörüne kopyalar.
# Sürüm ve özet bilerek sabittir: yeni bir llama.cpp sürümü, özetiyle
# birlikte burada elle güncellenir.
set -euo pipefail

LLAMA_TAG="b13368"
ASSET="llama-${LLAMA_TAG}-bin-macos-arm64.tar.gz"
SHA256="615d610946ca893197d29d6fe4fced29db4a65aafc06c6883617902cdf8b066c"
URL="https://github.com/ggml-org/llama.cpp/releases/download/${LLAMA_TAG}/${ASSET}"

CACHE="build/llama"
OUT="${CACHE}/${LLAMA_TAG}"
ARCHIVE="${CACHE}/${ASSET}"

if [ -x "${OUT}/llama-server" ]; then
  echo "llama-server hazır: ${OUT}/llama-server"
  exit 0
fi

mkdir -p "$CACHE"
if [ ! -f "$ARCHIVE" ]; then
  echo "İndiriliyor: $URL"
  curl --fail --location --proto '=https' --tlsv1.2 \
    --output "${ARCHIVE}.part" "$URL"
  mv "${ARCHIVE}.part" "$ARCHIVE"
fi

ACTUAL="$(shasum -a 256 "$ARCHIVE" | cut -d' ' -f1)"
if [ "$ACTUAL" != "$SHA256" ]; then
  echo "SHA-256 tutmuyor: beklenen $SHA256, bulunan $ACTUAL" >&2
  rm -f "$ARCHIVE"
  exit 1
fi

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
tar -xzf "$ARCHIVE" -C "$STAGE"

SERVER="$(find "$STAGE" -type f -name llama-server -perm -u+x | head -n1)"
[ -n "$SERVER" ] || { echo "Arşivde llama-server yok" >&2; exit 1; }
BIN_DIR="$(dirname "$SERVER")"

rm -rf "$OUT"
mkdir -p "$OUT"
cp "$SERVER" "$OUT/"
# Sunucunun yüklediği kitaplıklar (@rpath/@loader_path ile yanında aranır).
find "$BIN_DIR" -maxdepth 1 \( -name '*.dylib' -o -name '*.metal' \) \
  -exec cp -P {} "$OUT/" \;
# İndirilen dosyaların karantina işareti uygulama imzasına girmesin.
xattr -cr "$OUT"
echo "llama-server hazır: ${OUT}/llama-server"
ls -lh "$OUT"
