# macOS dağıtımı: .dmg nasıl paketlenir

Bu proje için tek komut: `scripts/package_macos_dmg.sh`.

## Hızlı yol (kendi Mac'inde dene)

```bash
cd /Volumes/public/proje/firfilemanager5
./scripts/package_macos_dmg.sh
```

Çıktı: `build/macos/dmg/FirFileManager-<sürüm>-<mimari>.dmg`

- `flutter build macos --release` çalışır
- Uygulama **adhoc** imzalanır (`codesign --sign -`)
- DMG içine `fir_file_manager.app` + `Applications` kısayolu konur (sürükle-bırak kurulum)
- `hdiutil verify` ile bütünlük doğrulanır

Adhoc imza yalnızca **bu** Mac'te sorunsuz açılır. Başka bir Mac'e kopyalarsan
Gatekeeper "geliştirici doğrulanamadı" der; kullanıcı Sistem Ayarları → Gizlilik ve
Güvenlik'ten izin vermek zorunda kalır.

## Evrensel ikili (Intel + Apple Silicon)

```bash
UNIVERSAL=1 ./scripts/package_macos_dmg.sh
```

Flutter release derlemesi tek mimari üretir. Betik arm64'ü Flutter ile, x86_64'yü doğrudan
`xcodebuild` ile derleyip `lipo -create` ile tek yürütülebilir dosyada birleştirir, sonra
birleşik uygulamayı yeniden imzalar. Sonuç dosya adı `...-universal.dmg` olur.

## Dağıtıma uygun imza (başka Mac'lerde uyarısız açılsın)

Gereken: Apple Developer Program üyeliği + **Developer ID Application** sertifikası.
Bu makinede şu an yalnızca "Apple Development" sertifikası var
(`security find-identity -v -p codesigning` ile kontrol edilir).

```bash
CODESIGN_IDENTITY="Developer ID Application: AD SOYAD (TEAMID)" \
  ./scripts/package_macos_dmg.sh
```

Betik `--options runtime` (hardened runtime) ve `Release.entitlements` ile imzalar.
`--deep` **kullanılmaz**: Flutter'ın gömülü framework'leri zaten imzalıdır, `--deep`
notarization'ı bozar ve gerçek imza hatasını gizler.

## Notarization (Apple'ın taramasından geçirme)

```bash
NOTARIZE=1 \
APPLE_ID="sen@ornek.com" \
TEAM_ID="TEAMID" \
APP_PASSWORD="xxxx-xxxx-xxxx-xxxx" \
CODESIGN_IDENTITY="Developer ID Application: AD SOYAD (TEAMID)" \
  ./scripts/package_macos_dmg.sh
```

`APP_PASSWORD` hesabın şifresi değil, appleid.apple.com → "App-Specific Passwords"
altında üretilen tek kullanımlık paroladır. Betik sırasıyla
`notarytool submit --wait` → `stapler staple` → `stapler validate` çalıştırır.

> Parola hiçbir dosyaya yazılmaz; yalnızca ortam değişkeni olarak okunur (AGENTS.md §4).

## Elle yapmak istersen (betiksiz)

```bash
flutter build macos --release
codesign --force --options runtime --timestamp \
  --entitlements macos/Runner/Release.entitlements \
  --sign "Developer ID Application: ..." \
  build/macos/Build/Products/Release/fir_file_manager.app

mkdir -p /tmp/dmg && cp -R build/macos/Build/Products/Release/fir_file_manager.app /tmp/dmg/
ln -s /Applications /tmp/dmg/Applications
hdiutil create -volname FirFileManager -srcfolder /tmp/dmg -ov -format UDZO FirFileManager.dmg
```

## Bilinen uyarılar

- `hdiutil ... is deprecated` / `diskutil image ...` uyarıları macOS 26'dan geliyor;
  komutlar hâlâ çalışıyor. `create-dmg` kendi içinde `hdiutil` kullandığı için bu uyarılar
  betikten bastırılamaz.
- `create-dmg` bazen "couldn't unmount - resource busy" der; imaj yine de doğru üretilir
  (betik `hdiutil verify` ile kontrol eder).
- `.app` adı `fir_file_manager` kalıyor çünkü `macos/Runner/Configs/AppInfo.xcconfig`
  içindeki `PRODUCT_NAME` bu. Finder'da "FirFileManager" görmek istersen o değeri
  değiştirip yeniden derle — ama bu, uygulamanın çalıştırılabilir adını da değiştirir.

## Sürüm numarası

`pubspec.yaml` biçimi: `<ana>.<ara>.<yama>+<derleme>`, örn. `1.2.0+2`.

`scripts/package_macos_dmg.sh` her çalıştığında **son sayıyı bir artırır** ve
`pubspec.yaml`'a geri yazar; `flutter build` sürümü oradan okuduğu için uygulamanın
`Info.plist` değerleri de otomatik güncellenir.

- DMG adı tam sürümü taşır: `FirFileManager-1.2.0.2-arm64.dmg`
- Artırmayı atlamak için: `ARTIRMA=0 ./scripts/package_macos_dmg.sh`
- Ana/ara/yama sürümünü elle yükseltmek için `pubspec.yaml`'daki ilk üç sayıyı değiştirin,
  derleme numarası kaldığı yerden artmaya devam eder.

Doğrulama:

```bash
/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" \
  build/macos/Build/Products/Release/fir_file_manager.app/Contents/Info.plist
/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" \
  build/macos/Build/Products/Release/fir_file_manager.app/Contents/Info.plist
```
