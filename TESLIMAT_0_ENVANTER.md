# Teslimat 0 — Güvenli başlangıç ve envanter

Tarih: 2026-09-09

Bu kayıt, `C:\Users\melih\Downloads\DUZELTILMIS_UYGULAMA_PLANI.md` içindeki Teslimat 0 çıkış koşullarını sabitler. Üretim davranışı değiştirilmemiştir.

## Çalışma ağacı

- Çalışma ağacı zaten geniş kapsamlı, kullanıcının sahip olduğu izlenen ve izlenmeyen değişiklikler içeriyor.
- Bu envanter hiçbir mevcut değişikliği geri almaz, biçimlendirmez veya sahiplenmez.
- Sonraki teslimatlar yalnız kendi açıkça izinli dosyalarını değiştirir.

## Sahiplik haritası

- Kuyruk sahibi: `lib/features/file_operations/operation_manager/operation_scheduler.dart`
- Ortak aktarım sahibi: `lib/features/file_operations/file_operations_service.dart`
- UI girişleri: `lib/features/shell_adaptive/file_operations_actions.dart` ve `dual_pane_shell.dart`
- Ortak provider sözleşmesi: `lib/core/storage/storage_provider.dart`
- Protokol adaptörleri: `lib/core/storage/providers/`
- Senkron girişinin ortak akışı: `FileOperationsActions.syncPanels(...)`

## Test grupları ve komutlar

| Grup | Konum | Komut |
|---|---|---|
| Scheduler/birim | `test/features/file_operations/operation_manager/` | `flutter test test/features/file_operations/operation_manager/operation_scheduler_test.dart` |
| Provider | `test/core/storage/` | `flutter test test/core/storage/` |
| WebDAV | `test/core/storage/webdav_*` | `flutter test test/core/storage/webdav_inventory_test.dart test/core/storage/webdav_provider_chunking_test.dart` |
| SMB | `test/core/storage/smb_provider_test.dart` | `flutter test test/core/storage/smb_provider_test.dart` |
| UI/widget | `test/features/`, `test/widget_test.dart` | `flutter test test/features test/widget_test.dart` |
| Gerçek servis | `test/integration/` | `flutter test test/integration/storage_targets_test.dart` (`FIR_TEST_TARGETS` gerekli) |
| Analiz | proje kökü | `flutter analyze` |
| Windows | proje kökü | `flutter build windows --release` |
| Android | proje kökü | `flutter build apk --debug` |

## Bilinen doğrulama durumu

- Önceki çalışmada SMB provider ve aktarım toplu testleri ile hedefli analiz çalıştırıldı; gerçek SMB2 sunucu doğrulaması yoktur.
- Windows'ta SMB1 modem hedefiyle gerçek Yerel → SMB kopya denenmiştir. SMB2 hedefi ve SMB → Yerel / SMB → SMB canlı senaryoları doğrulanmadı.
- Android release APK daha önce üretildi; Android gerçek SMB bağlantısı başarısızdır ve yeni hata teşhisi için debug APK manuel olarak üretilmelidir.
- Linux ve macOS derlenmedi/çalıştırılmadı. WebDAV, FTP ve SFTP gerçek servis testleri bu envanterde yapılmadı.
- Tam Flutter test paketi için bu kayıtla ilişkilendirilmiş güvenilir bir başlangıç sonucu yoktur; bu bir başarısızlık değil, Teslimat 1 başlamadan önce yeniden çalıştırılacak açık doğrulama boşluğudur.

## Teslimat 0 sonucu

Test grupları, komutlar, sahiplik sınırları, platform durumu ve erişilemeyen gerçek servisler kayda alındı. Sonraki tek iş Teslimat 1: `OperationScheduler` regresyon korumasıdır.
