#!/usr/bin/env bash
# fir_file_manager.app -> sürüklenebilir bir .dmg üretir.
#
#   ./scripts/package_macos_dmg.sh                     # release + adhoc imza (yerel test)
#   UNIVERSAL=1 ./scripts/package_macos_dmg.sh         # arm64 + x86_64 evrensel ikili
#   CODESIGN_IDENTITY="Developer ID Application: AD SOYAD (TEAMID)" \
#     ./scripts/package_macos_dmg.sh                   # dağıtıma uygun imza
#   NOTARIZE=1 APPLE_ID=... TEAM_ID=... APP_PASSWORD=... \
#     ./scripts/package_macos_dmg.sh                   # imzala + notarize + staple
set -euo pipefail

APP_NAME="FirFileManager"
BUNDLE_NAME="fir_file_manager"
# Sürüm biçimi: <ana>.<ara>.<yama>+<derleme>. Her üretimde SON sayı bir artar;
# DMG adı da bu tam sürümü taşır (1.2.0+1 -> 1.2.0.1) ki iki üretim birbirine
# karışmasın. ARTIRMA=0 ile mevcut sürüm olduğu gibi kullanılır.
BUMP="${ARTIRMA:-1}"
SEMVER="$(grep -m1 '^version:' pubspec.yaml | sed 's/^version: *//' | cut -d+ -f1)"
BUILD="$(grep -m1 '^version:' pubspec.yaml | sed 's/^version: *//' | cut -d+ -f2)"
BUILD="${BUILD:-0}"

if [ "$BUMP" != "0" ]; then
  BUILD=$((BUILD + 1))
  # `flutter build` sürümü buradan okur; artırılmış değer geri yazılır.
  sed -i '' "s/^version: .*/version: ${SEMVER}+${BUILD}/" pubspec.yaml
fi
VERSION="${SEMVER}.${BUILD}"
OUT_DIR="build/macos/dmg"
APP_PATH="build/macos/Build/Products/Release/${BUNDLE_NAME}.app"
ARCH_LABEL=""

log() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }

if [ "${UNIVERSAL:-0}" = "1" ]; then
  ARCH_LABEL="universal"
  log "Release derlemesi (arm64)"
  flutter build macos --release

  log "x86_64 dilimi derleniyor"
  xcodebuild -workspace macos/Runner.xcworkspace -scheme Runner \
    -configuration Release -derivedDataPath build/macos_x86 \
    ARCHS=x86_64 ONLY_ACTIVE_ARCH=NO build >/dev/null

  log "İki mimari birleştiriliyor"
  lipo -create "${APP_PATH}/Contents/MacOS/${BUNDLE_NAME}" \
    "build/macos_x86/Build/Products/Release/${BUNDLE_NAME}.app/Contents/MacOS/${BUNDLE_NAME}" \
    -output "${APP_PATH}/Contents/MacOS/${BUNDLE_NAME}.fat"
  mv "${APP_PATH}/Contents/MacOS/${BUNDLE_NAME}.fat" \
    "${APP_PATH}/Contents/MacOS/${BUNDLE_NAME}"
  chmod +x "${APP_PATH}/Contents/MacOS/${BUNDLE_NAME}"
  lipo -info "${APP_PATH}/Contents/MacOS/${BUNDLE_NAME}"
else
  ARCH_LABEL="$(uname -m)"
  log "Release derlemesi"
  flutter build macos --release
fi

[ -d "$APP_PATH" ] || { echo "Uygulama bulunamadı: $APP_PATH" >&2; exit 1; }

# Yerel asistanın sunucusu (llama-server) uygulamanın içine konur; model
# DMG'ye girmez, kullanıcı isterse uygulama içinden indirilir. llama.cpp
# yalnızca Apple Silicon için hazır ikili yayımlar: Intel Mac'te asistan,
# bilgisayarda kurulu bir llama-server bulursa çalışır. LLAMA=0 ile atlanır.
if [ "${LLAMA:-1}" != "0" ]; then
  log "llama-server ekleniyor"
  ./scripts/fetch_llama_server.sh
  LLAMA_SRC="$(ls -d build/llama/b*/ | sort | tail -n1)"
  LLAMA_DST="${APP_PATH}/Contents/Resources/llama"
  rm -rf "$LLAMA_DST"
  mkdir -p "$LLAMA_DST"
  cp -P "$LLAMA_SRC"* "$LLAMA_DST/"
fi
DMG_PATH="${OUT_DIR}/${APP_NAME}-${VERSION}-${ARCH_LABEL}.dmg"

log "İmzalama"

# macOS anahtar zinciri, izin penceresi gösterebilmek için uygulamanın sabit bir
# kimliğe sahip olmasını ister. Ad-hoc imzada ("-") böyle bir kimlik yoktur, bu
# yüzden parola izni hiç sorulmaz ve kayıtlı kimlik bilgilerine erişilemez.
# Varsayılan olarak makinedeki ilk "Apple Development" kimliği kullanılır.
if [ -z "${CODESIGN_IDENTITY:-}" ]; then
  DISCOVERED_IDENTITY="$(
    security find-identity -v -p codesigning 2>/dev/null |
      grep -m1 'Apple Development' |
      sed -E 's/.*"(.*)"/\1/'
  )"
  if [ -n "$DISCOVERED_IDENTITY" ]; then
    CODESIGN_IDENTITY="$DISCOVERED_IDENTITY"
    echo "İmza kimliği bulundu: $CODESIGN_IDENTITY"
  fi
fi

if [ -n "${CODESIGN_IDENTITY:-}" ]; then
  # --deep kullanılmaz: Flutter'ın gömülü framework'leri zaten imzalı, --deep
  # notarization'ı bozar ve gerçek imza hatasını gizler.
  # Gömülü framework'ler Flutter tarafından adhoc imzalanır. Ana uygulama
  # sertifikayla imzalanınca farklı Team ID'ler oluşur ve dyld "different Team
  # IDs" hatasıyla uygulamayı açmaz. Bu yüzden içerideki her framework ve dylib
  # de aynı kimlikle yeniden imzalanır; sıra içten dışa doğrudur.
  FRAMEWORKS="$APP_PATH/Contents/Frameworks"
  LLAMA_DIR="$APP_PATH/Contents/Resources/llama"
  if [ -d "$LLAMA_DIR" ]; then
    # Önce kitaplıklar, sonra sunucu: hardened runtime yalnızca aynı ekip
    # kimliğiyle imzalı kitaplıkları yükler.
    find "$LLAMA_DIR" -type f -name "*.dylib" | while read -r lib; do
      codesign --force --options runtime --timestamp \
        --sign "$CODESIGN_IDENTITY" "$lib"
    done
    codesign --force --options runtime --timestamp \
      --sign "$CODESIGN_IDENTITY" "$LLAMA_DIR/llama-server"
  fi
  if [ -d "$FRAMEWORKS" ]; then
    find "$FRAMEWORKS" -type d -name "*.framework" -maxdepth 1 | while read -r fw; do
      codesign --force --options runtime --timestamp \
        --sign "$CODESIGN_IDENTITY" "$fw"
    done
    find "$FRAMEWORKS" -type f \( -name "*.dylib" -o -name "*.so" \) | while read -r lib; do
      codesign --force --options runtime --timestamp \
        --sign "$CODESIGN_IDENTITY" "$lib"
    done
  fi

  codesign --force --options runtime --timestamp \
    --entitlements macos/Runner/Release.entitlements \
    --sign "$CODESIGN_IDENTITY" "$APP_PATH"
  codesign --verify --strict --verbose=2 "$APP_PATH"
else
  echo "UYARI: kod imzalama kimliği bulunamadı, adhoc imza kullanılıyor."
  echo "Adhoc imzalı uygulamada macOS anahtar zinciri izin penceresi GÖSTERMEZ;"
  echo "kayıtlı parolalar okunamaz ve her bağlantıda yeniden sorulur."
  echo "Düzeltmek için: CODESIGN_IDENTITY=\"Apple Development: ...\" $0"
  if [ -d "$APP_PATH/Contents/Resources/llama" ]; then
    find "$APP_PATH/Contents/Resources/llama" -type f \
      \( -name "*.dylib" -o -name llama-server \) \
      -exec codesign --force --sign - {} \;
  fi
  codesign --force --sign - "$APP_PATH"
fi

log "DMG hazırlanıyor"
mkdir -p "$OUT_DIR"
rm -f "$OUT_DIR/${APP_NAME}"-*.dmg
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP_PATH" "$STAGE/"
ln -s /Applications "$STAGE/Applications"

if command -v create-dmg >/dev/null 2>&1; then
  create-dmg \
    --volname "$APP_NAME" \
    --window-pos 200 120 --window-size 640 400 \
    --icon-size 110 \
    --icon "${BUNDLE_NAME}.app" 160 190 \
    --hide-extension "${BUNDLE_NAME}.app" \
    --app-drop-link 470 190 \
    --no-internet-enable \
    "$DMG_PATH" "$STAGE" || true
fi
# create-dmg yoksa ya da süsleme adımında takıldıysa düz UDZO yeterli.
if [ ! -f "$DMG_PATH" ]; then
  hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" \
    -ov -format UDZO -quiet "$DMG_PATH"
fi

if [ -n "${CODESIGN_IDENTITY:-}" ]; then
  log "DMG imzası"
  codesign --force --sign "$CODESIGN_IDENTITY" --timestamp "$DMG_PATH"
fi

if [ "${NOTARIZE:-0}" = "1" ]; then
  log "Notarize"
  : "${APPLE_ID:?APPLE_ID gerekli}" "${TEAM_ID:?TEAM_ID gerekli}" \
    "${APP_PASSWORD:?APP_PASSWORD (app-specific) gerekli}"
  xcrun notarytool submit "$DMG_PATH" \
    --apple-id "$APPLE_ID" --team-id "$TEAM_ID" --password "$APP_PASSWORD" --wait
  xcrun stapler staple "$DMG_PATH"
  xcrun stapler validate "$DMG_PATH"
fi

log "Bitti"
hdiutil verify "$DMG_PATH" >/dev/null && echo "hdiutil verify: OK"
ls -lh "$DMG_PATH"
echo
echo "Kurulum: DMG'yi aç, ${BUNDLE_NAME}.app'i Applications'a sürükle."
