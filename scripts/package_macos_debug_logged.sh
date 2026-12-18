#!/usr/bin/env bash
# Hata ayıklama için: debug (assertion'lar açık) derleme + dosyaya log yazan sürüm.
# Log: ~/Library/Logs/FirFileManager/debug-<tarih>.log
set -euo pipefail

APP_NAME="FirFileManager"
BUNDLE_NAME="fir_file_manager"
OUT_DIR="build/macos/dmg"
LOG_DIR="$HOME/Library/Logs/FirFileManager"
mkdir -p "$OUT_DIR" "$LOG_DIR"
LOG_FILE="$LOG_DIR/debug-$(date +%Y%m%d-%H%M%S).log"

echo "==> Debug derlemesi"
flutter build macos --debug

APP_PATH="build/macos/Build/Products/Debug/${BUNDLE_NAME}.app"
[ -d "$APP_PATH" ] || { echo "Uygulama bulunamadı: $APP_PATH" >&2; exit 1; }

echo "==> Log dosyası: $LOG_FILE"
# stdout/stderr doğrudan dosyaya: Flutter debugPrint ve debugPrintStack buraya düşer.
"$APP_PATH/Contents/MacOS/${BUNDLE_NAME}" >"$LOG_FILE" 2>&1 &
APP_PID=$!
echo "Uygulama başladı (pid $APP_PID). Kapatmak için: kill $APP_PID"
echo "Canlı izlemek için:  tail -f \"$LOG_FILE\""
