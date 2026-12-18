# TC/DC İşlem Mantığı → Fir File Manager Uygulama Planı

**Kaynak rapor:** `TC-ISLETIM-RAPORU.md` (v2, kod düzeyi)
**Hedef sistem:** bu depo — katman sözleşmesi: `AGENTS.md` + `workflow.md`
**Tarih:** 2026-10-23 · **Durum:** PLAN v2 (performans öncelikli yeniden sıralandı) · **Versiyon:** mevcut `v1.0.2`

> **v2 değişikliği:** Kullanıcı raporu: kopyalama fiilen kullanılamayacak kadar yavaş
> (WebDAV/bulutta hazırlık dakikalarca, hız düşük, %100 sonrası bekleme, arada hata).
> Kanıtlı darboğaz analizi yapıldı; TC/DC paritesi Fazları 5. sıraya düştü. Yeni sıralama aşağıda.

---

## 1. PERFORMANS KÖK NEDENLERİ (kanıtlı — dosya:satır)

### K1. Hazırlık taraması sıralı ve transferle hiç örtüşmüyor
- `file_tree_inventory_service.dart:229-251`: alt dizinler tek tek `await` ile geziliyor.
- Dizin başına **2 sıralı remote istek**: `stat()` (`:203`) + `list()` (`:223-226`).
- WebDAV'da `stat()` tek istek değil, **parent'ın tam PROPFIND listesi** (`webdav_provider.dart:313`), bulunamazsa parent bir daha listeleniyor (`:320`).
- WebDAV `list()` = PROPFIND **Depth:1** (klasör başına ayrı istek); `depth=infinity` (tek istekle tüm ağaç) hiç kullanılmıyor.
- `file_operations_service.dart:900`: `_buildTransferPlan` **bitmeden tek bayt transfer başlamıyor**. TC bunu çözmüş: sayım sürerken işlem başlayabilir (rapor §1.1 "[H 2135] ? göster").

### K2. Sıfır eşzamanlılık + dosya başına protokol vergisi
- Kopya döngüsü %100 sıralı (`file_operations_service.dart:567-596, 1006`); hiçbir `Future.wait` yok.
- WebDAV hedefte dosya başına işlem: staging PUT + PROPFIND(çakışma) + backup MOVE + publish MOVE + PROPFIND(doğrulama) + staging DELETE ≈ **5-7 HTTP turu** (`webdav_provider.dart:693, 886-997, 999-1021`). Multipart parçalar **sırayla** yükleniyor, 3 birleştirme dosyası ekstra PUT (`manual_multipart_provider.dart:237-275`).
- webdav_client her indirmeden önce gereksiz OPTIONS atıyor (paket içi `webdav_dio.dart:293`) → dosya başına +1 RTT.
- Politika modelinde concurrency alanı yok (`database_models.dart:51-67`).
- `_manifestFileForPath` O(n²) (`file_operations_service.dart:599-606`) — 10k dosyada CPU maliyeti.

### K3. Veri yolu her yerde iki-fazlı tam-buffer
- WebDAV `write()`: stream önce tamamını diske yazılır, **sonra** PUT (`webdav_provider.dart:617-683`) — indirme ve yükleme asla eşzamanlı değil.
- WebDAV→X `copy()`: indir→disk→geri yükle (`:1218-1334`).
- Drive: **tüm dosya RAM** + multipart upload `UploadOptions.defaultOptions` = resumable DEĞİL → **~5 MB üstü Drive upload hata alır** (`google_drive_provider.dart:284-325` + paket varsayılanı).
- OneDrive/Dropbox: RAM tampon + tek istek; Dropbox 150 MB sınırı, upload_session yok (`onedrive_provider.dart:355-390`, `dropbox_provider.dart:244-276`). Nextcloud `readAsBytesSync` (`nextcloud_provider.dart:292-300`).

### K4. %100 sonrası bekleme = hedefin yeniden sıralı taraması
- `verifyCopies` açıksa: `verifyEntryTree` hedefi **baştan tam tarıyor** — hazırlık maliyetinin aynısı ikinci kez (`file_tree_verification_service.dart:185-190`).
- Move'da (ayar kapalı olsa bile!) `verifyTargets` **dosya başına `stat()`** = dosya başına PROPFIND-parent (`:126-128`; koşul `file_operations_service.dart:1067`).
- Remote move'da silme planı için **üçüncü tam yürüyüş** (`_buildDeletePlan`, `:675-703`) + N×DELETE.
- Yani: prep-taraması + kopya + doğrulama-taraması (+ move'da silme-taraması) = aynı ağaç 3 kez, hep sıralı.

### K5. Hata politikası: hatanın bedeli = tüm işin silinmesi
- Hiçbir transfer yolunda retry yok. WebDAV send/receive timeout 10 dk tek isteğe (`webdav_provider.dart:21-24`) → yavaş bağlantıda 95 MB PUT patlar.
- `WebdavProvider.stat()` **her hatayı `notFound` diye sarıyor** (`:334-341`) → geçici ağ hatası "dosya eksik / sayı uyuşmuyor" doğrulama hatasına dönüşüyor (yanıltıcı hata; AGENTS §4 🔒 ihlali).
- Cloud sağlayıcılar ham `DetailedApiRequestError`/`Exception` fırlatıyor, `StorageException` sarımı yok (`onedrive_provider.dart:198-200,383`, `dropbox_provider.dart:81,278`) — AGENTS §2.6 🔒 ihlali.
- Tek hatada yarısı kopyalanmış ağaç **geri siliniyor** (`file_operations_service.dart:1211, 1290-1304`) — kullanıcı sıfırdan başlıyor.

### K6. Sessiz veri kaybı riski (hızdan bağımsız, kritik bug)
- Cloud `list()`lerde **sayfalama yok**: Drive `nextPageToken` (`google_drive_provider.dart:142-166`), OneDrive `@odata.nextLink` (`onedrive_provider.dart:188-218`), Dropbox `cursor/has_more` (`dropbox_provider.dart:61-101`) yok sayılıyor → 1000+ çocuklu klasörde kopya **sessizce eksik** kalır.

---

## 2. YENİ TESLİMAT SIRASI

> Kurallar: her faz tek başına doğrulanır (FakeStorageProvider + latency ile deterministik
> test; gerçek sunucu testi yapılmadıysa "doğrulanmadı" denir — AGENTS §10). Scheduler tek
> kuyruk sahibi kalır (🔒); eşzamanlılık **job içinde** (yaprak-dosyalar/parçalar) eklenir,
> ikinci kuyruk oluşturulmaz. Yol işlemleri daima `provider.normalizePath/joinPath` ile.

### FAZ P0 — Hata düzeltmeleri (küçük, kırıcı değil; diğer her şeyden önce)
1. **Cloud list sayfalaması** (K6): Drive/OneDrive/Dropbox/Nextcloud `list()` tam sayfa
   toplama. Test: 1000+ çocuklu fixture'ta eksiksiz liste.
2. **WebDAV `stat()` hata sınıflandırması** (K5): timeout/socket → `networkError`,
   404 → `notFound`. Bu düzeltme yanlış-uyuşmazlık doğrulama hatalarını da bitirir.
3. **Cloud ham hatalar → `StorageException`** (K5, AGENTS §2.6 🔒): her bulut
   adaptöründe yakala+sar; contract test dalı eklenir.
4. **Drive resumable upload** (K3): `UploadOptions(resumable: true)` ile >5 MB upload
   hatası düzeltmesi.
5. **`_manifestFileForPath` → Map lookup** (K2): O(n²) → O(1).

### FAZ P1 — Hazırlık maliyetinin kesilmesi (K1)
1. **Remote `stat()` ucuzlatma:** WebDAV/Nextcloud `stat()` = PROPFIND **Depth:0** tek
   istek (parent listesi değil); envanter taramasında child metadata zaten parent
   `list()` çıktısından geldiği için **dizin başına fazladan stat çağrısı kaldırılır**
   (`file_tree_inventory_service.dart:203` — ebeveyn-listesi yolu).
2. **PROPFIND depth-infinity denemesi:** destekleyen sunucuda tek istekle ağaç;
   desteklemeyene mevcut geziş fallback. Capability beyanına eklenir
   (`StorageCapabilities.supportsRecursiveListing`).
3. **Pipeline: sayarken kopyala** (TC §1.1 [H 2135] deseni): tarama ve transfer
   örtüşür; toplam ilerleme "bilinen kadar" gösterilir, sayım büyüdükçe güncellenir.
   UI'da "?" yerine büyüyen toplam. (En büyük UX+algı kazanımı.)

### FAZ P2 — Transfer eşzamanlılığı (K2)
1. **Dosya-başı paralel kopya:** manifest yaprakları N eşzamanlı (ayar: varsayılan 4,
   bağlantı profilinde `maxConcurrentTransfers`; scheduler-API'si değişmeden job İÇİNDE
   `Future.wait` havuzu). İlerleme toplulaştırması zaten bayt-tabanlı, uyumlu.
2. **Multipart parça paralelliği** (`manual_multipart_provider.dart:237-275`): parçalar
   N paralel; merge semantiği aynı.
3. **WebDAV dosya-başı transaction kırpma:** çakışma yoksa backup-MOVE atlanır;
   publish-doğrulaması PUT yanıtı/ bilinen boyutla yapılır, ek PROPFIND opsiyonel
   (verify ayardan); OPTIONS preflight'i devre dışı bırakmak için dio interceptor /
   third_party yaması (paket `webdav_client` — ayrı minor karar).
4. Manifest/`exists()` kontrolünün kopya öncesi toplu list'le yapılması (dizin
   başına 1 istek → dosya başına 1 istek yerine).

### FAZ P3 — Gerçek akış (streaming) veri yolları (K3)
1. **WebDAV→X copy:** disk-çift-tampon yerine `read()` stream'i doğrudan `dest.write()`
   (iptal/pause semantiği korunarak).
2. **WebDAV write:** boyut biliniyorsa geçici-dosya tamponlamasız doğrudan stream PUT
   (multipart kapalıyken).
3. **Cloud RAM tamponu kaldırma:** Drive/OneDrive/Dropbox `write()` — stream'dan
   resumable/upload_session append (`upload_session_start/append/finish`, Graph
   `createUploadSession`); `read()` de `bodyBytes` yerine stream.
4. **Pause/Cancel noktaları:** bu yeni akışlarda chunk-sınırı checkpoint (eski Faz 0.2
   ile birleşir — pause artık tüm yollarda gerçek).

### FAZ P4 — %100 sonrası beklemenin kaldırılması (K4)
1. **verifyEntryTree yeniden-taraması → manifest-tabanlı doğrulama:** hedef, bilinen
   yaprak listesiyle dizin-başı Depth:1 listelerle doğrulanır (tam re-scan değil);
   `verifyCopies` kapalıysa hiç doğrulama taraması yapılmaz.
2. **Move `verifyTargets`:** dosya-başı `stat()` yerine dizin-başı tek liste kıyası;
   move'da zorunluluk gözüktüyse bile batch.
3. **Remote move silme planı:** prep'te çıkarılan manifest yeniden kullanılır — üçüncü
   tam tarama kaldırılır.
4. **Doğrulama fazı görünür olur:** "Doğruluyor (i/n)" ayrı aşama etiketi — AGENTS §3
   "bekleme nedeni görünür" (kalıcı çözüm küçültmek, etiket teşhis).

### FAZ P5 — Dayanıklılık: hatanın bedeli tüm iş olmasın (K5)
1. **Geçici hata retry politikası:** istek-bazlı üstel backoff (timeout/5xx/connection
   reset'te, varsayılan 3 deneme; ayardan). Provider içi, `StorageException` semantiği
   korunur.
2. **Kısmi başarısızlık politikası:** tek dosya hatasında tüm ağacı silmek yerine
   "[Yeniden dene | Atla ve devam et | Tümünü durdur]"; TC/DC hata matrisi (rapor §1.4)
   Retry/Skip/SkipAll/Abort deseni. Yapışkan SkipAll.
3. **Timeout'lar:** WebDAV isteğe-bağlı (put timeout'u dosya boyutuna göre ölçekle);
   cloud client'lara açık timeout.
4. Bulunursa: yarım kalan dosya için resume altyapısı (eski Faz 5 — buraya terfi edebilir).

### FAZ S — Sözleşme/bütünlük borçları (önceki Faz 0; P fazları arasına sıkıştırılabilir küçük işler)
- Wipe hata-yutma + cancelToken (`file_operations_service.dart:1870-1878`, AGENTS §13 🔒).
- Pause durum makinesi (`paused` durumu; P3 ile birleşik).
- Sync'in OperationScheduler'a taşınması (önceki Faz 4.1, AGENTS §3 🔒) + senkron
  elle-path/Platform sızıntısı temizliği (önceki Faz 0.3).

### FAZ T — TC/DC parite özellikleri (KULLANICI İSTEMEZSE BEKLER — eski Faz 1-5)
Çakışma matrisi genişletme (older/newer/smaller/larger/compare), geri dönüşüm kutusu
(F8/Shift+F8), çok-pass wipe + hotkey, sync mirror/orphan/wipe-target + içerik kıyas +
two-way + glob filtre, arşiv seviye/kuyruk, move rename hızlı yolu, resume/append.
Detay önceki v1 plandaki maddelerdir; P fazları bittikten sonra önceliklendirilir.

---

## 3. ÖNERİLEN UYGULAMA TAKVİMİ (oturum başına tek görev)
1. P0.1 sayfalamalar (tek oturum: 4 provider + testler) — **sessiz veri kaybı, en kritik**
2. P0.2 + P0.3 hata sınıflandırma/sarım (WebDAV + cloud'lar + contract test dalları)
3. P0.4 + P0.5 (Drive resumable + manifest map)
4. P1.1 + P1.2 (stat Depth:0 + envanterden stat çıkarma + depth-infinity capability)
5. P1.3 pipeline (en büyük değişiklik; ayrı oturum, ayrıntılı test)
6. P2.1 + P2.2 paralellik (ayarlara `maxConcurrentTransfers` alanı — migration'lı)
7. P4 doğrulama küçültme (K4 kökünden çözülür)
8. P3 streaming (provider provider: WebDAV → Drive → OneDrive → Dropbox → Nextcloud)
9. P5 dayanıklılık (retry + kısmi başarısızlık diyaloğu)
10. FAZ S borçları → FAZ T parite (kullanıcı kararıyla)

## 4. DOĞRULAMA
- Her P maddesi: FakeStorageProvider (latency/failAfterBytes) deterministik testi +
  ilgili mevcut testlerin regresyonu + `flutter analyze`/custom_lint.
- WebDAV karşılaştırmalı smoke: yerel bir WebDAV container'a (docker) 1k küçük dosyalı
  fixture ile P öncesi/sonrası süre ölçümü — "hız arttı" iddiası ancak ölçümle raporlanır.
- Gerçek Drive/OneDrive/Dropbox ölçümü kullanıcı cihazında yapılır; yapılmayan
  doğrulama "doğrulanmadı" yazılır (AGENTS §10 🔒).

## 5. RİSKLER
- P1.3 pipeline: iptal/rollback semantiğiyle etkileşimli, en riskli değişiklik — ayrı
  oturum + tam test şartı.
- P2 paralellik: hedef sunucuların rate-limit'i (özellikle cloud) — varsayılan düşük (4),
  capability/yardan ayarlanabilir (`StorageCapabilities.maxConcurrentTransfers` — AGENTS §7).
- P3.3 upload_session: provider başına orta boy değişiklik; sırayla, her biri ayrı test.
- webdav_client paketi üçüncü-parti; yama gerekirse `third_party/`e kopyalama kararı
  kullanıcı onayı ister (depoda `third_party/smb_connect` örneği var).
