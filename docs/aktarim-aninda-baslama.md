# Madde 7 — Anında başlayan, doğru %100'de biten aktarım

**Tarih:** 19 Kasım 2026 · **Durum:** 7a + 7b tamam, 7c bekliyor
**Proje:** FirFileManager (`/Volumes/public/proje/firfilemanager5`)

## Sorun neydi

Kopyalama/tanımlama başlamadan önce kaynak ağacın **tamamı** taranıyordu. Kullanıcı
"Başladı" görüyor, ama ilk bayt ta ki tarama bitene kadar diske inmiyordu. Büyük bir
klasörde bu dakikalar sürebiliyor, `isPreparing` durumu ilerleme çubuğunu kilitliyordu.
Ayrıca ilerleme %100'e ulaştıktan sonra doğrulama çalıştığı için "bitti" hissi gecikiyordu.

## Ne değişti

| Katman | Değişiklik |
|---|---|
| `file_tree_inventory_service.dart` | `scan()` artık `onItem` geri çağrısı alıyor: bulunan her öğe tarama sürerken dışarı akıtılıyor. |
| `streaming_transfer_plan.dart` *(yeni)* | Seçilen her kök için artımlı keşif: `StreamedTransferFile` akışı, `discoveredBytes/discoveredFiles`, `walkDone`, `startAll()` ile kökler paralel başlıyor. |
| `file_operations_service.dart` | `_copyNow` bloklayan "hazırlık" fazını kaybetti; plan anında başlıyor, ilk dosya hemen kopyalanıyor, toplamlar aktarım sürerken büyüyor. `_measureEntry`/`_buildTransferPlan` gibi ölü yollar silindi. |
| Klasör kopyalama | `_copyDirectoryFromStreamingPlan` → `_prepareDestRoot` + `_streamLeavesFromPlan` (canlı kuyruk + worker pool). |
| Güvenlik | Hedef koruması (`kendi altına kopyalama` reddi) kuyruğa girmeden **önce** çalışıyor; aksi hâlde akışlı keşif hedefi kaynağın içine doğru takip edebiliyordu. |
| Taşıma | `move`, kaynağı silmeden önce tamamlanmış manifesti yeniden ölçüyor (`_measureEntryPlan`), yarım manifestle silme yapmıyor. |

## Doğrulama

```
flutter analyze --no-pub            → 0 error
flutter test --no-pub test/         → +470 test geçti, 2 atlandı (capability)
```

Yeni koruma testleri (`test/features/file_operations/transfer_start_and_completion_test.dart`):

1. **İlk dosya, tarama bitmeden kopyalanıyor** — kaynağın klasör listesi kapıda
   tutulurken `a.txt` hedefe ulaşıyor.
2. **Tamamlanma son olay** — `completed` yayınlandıktan sonra hiçbir `inProgress`
   durumu yeniden yayınlanmıyor.

Ek olarak, 7a sırasında ortaya çıkan üç gerçek hata düzeltildi: tek dosya kökünün
yanlışlıkla "var olmayan dosya" sayılması, symlink kökünde sağlayıcının hedefi hiç
çözmemesinin sessizce geçmesi ve `Future.wait` içindeki tarama hatasının sahipsiz
future olarak sızması.

## Senkron (19.000 dosya) — liste kasması ve gecikmeli başlama

Kullanıcı raporu: senkron önizlemesinde klasörler arasında gezinirken arayüz kasıyordu
ve "eşitle" dendikten sonra kopyalama yeniden "hesaplama" ile gecikiyordu.

| Sorun | Neden | Düzeltme |
|---|---|---|
| Liste kasıyordu | `_visibleItems` getter'ı ve dört durum sayacı **her karede** 19.000 öğeyi baştan tarıyordu | Filtre/sıralama/seçim değişmedikçe yeniden hesaplanmayan tek önbellek (`_invalidateVisible`) |
| Boş klasör taraması | Her klasör için tüm öğelerde `any` → karesel | Tek geçişli önek kümesi (`nonEmptyDirectoryPrefixes`) |
| Kopyalama gecikmesi | `executeSync` önce **ağacın tamamının** klasörlerini `exists` + `mkdir` ile hazırlıyordu | Hazırlık öğe bazında, o öğe yazılmadan hemen önce; klasör başına tek deneme |
| Önizleme yavaş | Her dosya için `exists()` **+** `stat()` (iki gidiş-dönüş) | Tek `stat()`; `notFound` = "yok" |
| Hedef sorguları sıraydı | 19.000 dosya için 19.000 sıralı gidiş-dönüş | `runWithConcurrency`, sınır 4 (`_probeOnlyConcurrency`), sonuçlar dizinle geri yazılarak kaynak sırası korunuyor |

**Bilinçli geri alım:** Klasör hazırlığında `exists` + `mkdir` yerine yalnızca `mkdir`
denenip `alreadyExists`'ın yutulması denendi; test bunun sahte bir başarı ürettiğini
gösterdi (mock `mkdir` hiç çalışmadığı hâlde senkron "tamamlandı" görünüyordu). AGENTS.md
§4 gereği hata yutulmadı, sorgu başına tek tur atan güvenli sürüme dönüldü.

**Yazma yolu değişmedi:** Paralelleştirme yalnızca **okuma** amaçlı hedef sorgularında.
`executeSync` dosyaları hâlâ sırayla yazıyor; FTP/SMB'nin seri kalma garantisi (AGENTS.md
§2.4) yazma tarafında aynen duruyor.

## Kalan iş (7c)

`verifyEntryTree` / `verifyTargets` hâlâ aktarım bittikten sonra seri çalışıyor.
Sıradaki adım: doğrulamayı dosya tamamlandıkça örtüştürmek, terminal `completed`
olayını gerçek %100'de tek seferde yayınlamak ve `move`'un `publishCompletion: false`
yolunu aynı akışa bağlamak.
