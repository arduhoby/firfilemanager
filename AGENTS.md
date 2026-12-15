# Fir File Manager — Birleşik Geliştirme Asistanı Sözleşmesi (AGENTS.md)

> **Bu belge bir öneri değil, bir sözleşmedir.** Bu kod tabanında değişiklik yapan her yapay zeka asistanı (Antigravity, Codex veya başka biri) aşağıdaki kuralları **her görevde, istisnasız** uygulamak zorundadır. Kullanıcının görevdeki açık talimatı önceliklidir; ama bir kuralla çelişen bir talep gelirse asistan susup kuralı çiğnemez — Bölüm 14'teki prosedürü izler.

Referans mimari belgesi: `workflow.md` (katman tanımları, `StorageProvider` sözleşmesi, sequence diyagramları, Hardening Rules). Bu belge workflow.md'nin **uygulanmasını zorunlu kılan** operasyonel sözleşmedir — workflow.md "ne" olduğunu, bu belge "nasıl bozulmadan değiştirileceğini ve nasıl doğrulanacağını" tanımlar.

### Kural Katmanları — Önce Bunu Oku

Bu belgedeki kurallar iki kategoriye ayrılır ve bu ayrım her yerde geçerlidir:

- 🔒 **MUTLAK (istisnasız).** Hiçbir gerekçeyle, kullanıcı ısrar etse bile, Bölüm 14'teki istisna prosedürüyle bile atlanamaz. Böyle işaretli bir kural ihlal edilecekse asistan **yapmaz**, nedenini açıklar ve güvenli bir alternatif sunar.
- 🔧 **MİMARİ DİSİPLİN (gerekçeli istisnaya açık).** Varsayılan olarak uygulanır, ama kullanıcı bilinçli olarak farklısını isterse Bölüm 14'teki prosedürle (açık uyarı + iz bırakan yorum) esnetilebilir.

Bir kuralın hangi kategoride olduğu kuralın yanında belirtilir. İşaretsiz kurallar 🔧 kabul edilir.

---

## 0. Neden Bu Belge Var

Bu proje; çok katmanlı (6 katman), çok platformlu (Windows/macOS/Linux/Android/iOS) ve çok protokollü (Local/FTP/SFTP/WebDAV/SMB/Cloud) bir dosya yöneticisidir. Bu tür sistemlerde en sık görülen hata şudur: **bir protokolü veya platformu düzeltirken, aralarındaki sıkı bağ (tight coupling) veya eksik soyutlama yüzünden başka biri sessizce bozulur.** Bu belgenin amacı bunu insan gözüyle fark etmeye değil, **kod yapısına, test disiplinine ve değişmez bir çalışma sırasına** bağlamaktır.

---

## 1. Kapsam ve Değişiklik Disiplini 🔧

- Her görev **tek, küçük ve doğrulanabilir bir davranış değişikliğidir.** Görev dışı hata düzeltmesi, yeniden adlandırma, biçimsel düzenleme veya refactor yapılmaz.
- Çalışan davranış açıkça istenmedikçe korunur; varsayımla değiştirilmez. Büyük yeniden yazım yerine küçük, geri alınabilir değişiklik tercih edilir.
- Değişiklik yapılmadan **önce** şunlar netleştirilir: değiştirilecek davranış, izinli/dokunulmayacak katmanlar, ilgili testler, tamamlanma ölçütü.
- Gerekli görünmeyen dosya hemen değiştirilmez; gerekliliği ve platform/protokol etkisi açıklanır, kapsam anlamlı şekilde büyürse kullanıcı onayı alınır.
- `lib/core/storage/`, `lib/features/file_operations/` veya herhangi bir provider dosyasında değişiklik yapmadan önce asistan `workflow.md`'yi okuyup ilgili katmanın sözleşmesini ve hangi sequence diyagramlarında (Navigation/Copy/Cancel/Backgrounding) rol aldığını tespit eder.
- Değişikliğin **sadece tek bir adaptörü mü** (örn. yalnızca `FtpProvider`), yoksa **ortak sözleşmeyi mi** (`StorageProvider`, `FileEntry`, `TransferProgress`, `StorageException`) etkilediği belirlenir. Sözleşme değişiyorsa bu kullanıcıya **açıkça belirtilir** ve hangi diğer adaptörlerin etkileneceği listelenir — sessizce "sadece FTP'yi düzelttim" denip arayüz değiştirilmez.
- **Bölüm 8'deki paket ayrımı gibi geniş kapsamlı mimari girişimler, bu maddenin "tek/küçük görev" ilkesinin istisnasıdır ama bu yüzden serbestçe yapılamaz** — yalnızca kullanıcının ayrıca, açıkça talep ettiği ayrı bir görev olarak ele alınır, başka bir işin yan ürünü/"madem buradayım" mantığıyla asla yapılmaz.

---

## 2. Mutlak Mimari Sınırlar

1. 🔧 **Sunum katmanı (Katman 1-2) hiçbir protokol kütüphanesini doğrudan import edemez.** `package:ftpconnect`, `package:dartssh2`, `package:webdav_client`, `package:smb_connect`, herhangi bir cloud SDK'sı — bunlar yalnızca Katman 6 (Protokol Adaptörleri) içinde görünebilir. UI/Controller/Workspace katmanları yalnızca `StorageProvider` arayüzüyle konuşur. Ortak operasyon servisi (`FileOperationsService`, `OperationScheduler`) hiçbir protokole özel hata veya bağlantı ayrıntısı bilmez.
2. 🔧 **Yol (path) mantığı asla ortak kodda elle işlenmez.** `path.split('\\')`, `path.contains('/')`, sürücü harfi kontrolü yasaktır. Her zaman `provider.normalizePath()` / `provider.joinPath()` kullanılır.
3. 🔧 **`StorageProvider` arayüzüne yeni bir metot eklemeden önce**, bunun gerçekten *tüm* adaptörlerde (Local, FTP, SFTP, WebDAV, SMB, cloud'lar) anlamlı şekilde implemente edilebileceği doğrulanır. Edilemiyorsa, `StorageCapabilities` üzerinden opsiyonel yetenek olarak modellenir (Bölüm 7), zorunlu arayüz metodu olarak değil. Ortak sözleşme, tüm provider'lar ve testleri incelenmeden değiştirilmez.
4. 🔧 **Stateful protokoller (FTP gibi) kendi iç durumunu (CWD vb.) kendi adaptörü içinde yönetir**, bu durum asla üst katmanlara sızdırılmaz.
5. 🔒 **Her `read()`/`write()` stream'i, `CancelToken.isCancelled` tetiklendiğinde gecikmeden soketi kapatır** (`destroy()`/`abort()`) ve kaynakları serbest bırakır. Veri/kaynak sızıntısına yol açacağı için bu davranış hiçbir gerekçeyle atlanamaz; her adaptörde ayrı ayrı doğrulanmak zorundadır (Bölüm 5 — Contract Test).
6. 🔒 **Hatalar her zaman standart `StorageException`** (`notFound`, `accessDenied`, `networkError`, `timeout`, `alreadyExists`) olarak fırlatılır. Protokole özel ham hata (`SocketException`, `FTPReplyException` vb.) asla Katman 6 dışına sızmaz — adaptör içinde yakalanıp dönüştürülür. Provider'lar standart ilerleme/hata modeli üretir.
7. 🔧 **Android ve masaüstü davranışları ayrı adaptör sınırlarında kalır.** Ortak iş mantığına yeni dağınık `Platform.is...` kontrolleri eklenmez; her platform sorumluluğu ayrı teslimattır. Platforma özel geçici çözüm asla Katman 1-3'e sızdırılmaz — platform farkları yalnızca Katman 6 içinde ele alınır.
8. 🔧 **Tek senkronizasyon uygulaması vardır**; tüm girişler mevcut `syncPanels(...)` akışını kullanır — paralel/alternatif bir sync yolu oluşturulmaz.

---

## 3. Operasyon, Kuyruk, İptal ve Durum Yönetimi 🔒

Bu bölümdeki tüm kurallar **mutlaktır** — veri bütünlüğü ve kullanıcı güvenini doğrudan etkiler, istisnaya açık değildir.

- **`OperationScheduler` tek kuyruk sahibidir.** UI veya provider içinde ikinci kuyruk ya da ikinci "durum gerçeği" oluşturulmaz; UI yalnızca scheduler'ın salt-okunur anlık görüntüsünü (snapshot) kullanır.
- **Hafif işler:** Rename, klasör oluşturma ve dosya oluşturma gibi kısa meta-veri işleri scheduler'a `lightweight: true` ile girer. Eşzamanlı iş sınırına sayılmazlar ve sıradaki uzun işlerin önüne geçebilirler. Çalışan ya da kendilerinden önce sıraya girmiş bir işle aynı kaynağı istiyorlarsa beklerler. Veri aktaran hiçbir iş (copy, move, delete, sync, arşiv, parçalama) hafif işaretlenmez.
- Operasyon kimliği; kuyruk, ilerleme, hata ve iptal boyunca **korunur**. Kaynak/hedef kilitleri merkezi yönetilir; FIFO yalnızca çakışma durumunda bekler.
- Temel operasyon durumları: `queued`, `waitingForResources`, `running`, `cancelling`, `cancelled`, `completed`, `failed`. Bekleme nedeni kullanıcıya görünür olur; tamamlanma, hata ve iptal birbirinden **ayrı** durumlardır (biri diğerine indirgenmez).
- **Tekil iptal ve tümünü iptal ayrı komutlardır.** Kuyrukta bekleyen iptal edilen iş hiç başlamaz; çalışan bir işin iptali diğer işleri etkilemez.
- İptal sinyali scheduler'dan provider'a taşınır; yarım/geçici çıktılar güvenle temizlenir ve nihai durum `cancelled` olarak kalır (başka bir duruma yuvarlanmaz).

### 3A. Tek Operasyon Motoru — "Bir Kez Düzelt, Her Yerde Düzelsin" 🔒

Amaç: bir alt adımdaki hata (ör. kopyalama, doğrulama, geri alma) **tek yerde** düzeltilir ve bu düzeltme o alt adımı kullanan **tüm** işlemlere aynı anda yansır.

- **Tüm dosya işlemleri tek motordan çalışır:** copy, move, delete, rename, mkdir, yeni dosya, paste, senkronizasyon (sync), zip, unzip, parçala/birleştir (split/merge) ve güvenli silme. Giriş noktası `FileOperationsService`, kuyruk ve kilit sahibi `OperationScheduler`'dır. Her işlem bir `OperationJob` olarak kuyruğa girer; kuyruğu, kilitleri veya iptal yolunu atlayan işlem yoktur.
- **Motor dışındaki kod** (UI, controller, coordinator, sync runner, context menu komutları) provider'ın yazan/silen metotlarını (`copy`, `write`, `delete`, `move`, `rename`, `mkdir`, `createFile`), arşiv motorunu (`compress*`, `copyArchiveTo`, `extract`, `cancelCurrentOperation`) veya parçalama motorunu (`split`, `merge`) **doğrudan çağıramaz**; yalnızca motoru çağırır. Okuma (`list`, `stat`, `exists`, önizleme için `read`) serbesttir.
- **Her alt adımın tek uygulaması vardır:** planlama (envanter), hedef hazırlama (yedek/geçici dosya), yaprak aktarımı, doğrulama, yayınlama/geri alma, temizlik, iptal/duraklatma, ilerleme ve aşama bildirimi. Yeni bir işlem bu adımlardan birine ihtiyaç duyarsa ortak olanı kullanır; **kopyasını yazmaz.**
- **Düzeltme alt adımın kendisinde yapılır.** Hata ortak bir adımdaysa yalnızca tek bir işleme (ör. yalnızca sync içine) yama yapılmaz. Bir işleme özgü davranış gerekiyorsa (ör. sync'te değiştirilme zamanının korunması) ortak adıma parametre/seçenek olarak eklenir.
- **Kod seviyesinde denetim:** `test/quality/single_operation_engine_guard_test.dart` bu kuralı denetler. Bugün kurala uymayan bilinen yerler testte "bilinen borç" listesinde durur. Listeye **yeni kayıt eklenemez**, sayılar yalnızca azaltılabilir. Bir borç kapatılınca kaydı da listeden silinir; test, kapanmış ama listede kalan kaydı da hata olarak raporlar.

**Geçiş durumu (bilinen borçlar, 2026-12-15):**
1. ~~Senkronizasyon kuyruğu atlıyor ve kendi kopyalama/yedek/geri alma kodunu kullanıyor~~ — kapandı. Faz 2: sync `OperationType.synchronize` işi olarak kuyruğa giriyor (`sync_operation_scheduler_test.dart`). Faz 3: sync ve copy aynı yaprak aktarımını (`_transferLeaf`) ve aynı hedef işlemini (`_beginTargetTransaction` / `_commitTargetTransaction` / `_rollbackTargetTransaction`) kullanıyor (`sync_leaf_transfer_test.dart`). Koruma testi, servis içinde `provider.copy` çağrısının ve yedek/geri yükleme çağrılarının yalnızca bu ortak adımlarda kalmasını denetler.
2. ~~Zip/unzip ve parçala/birleştir UI katmanından doğrudan çalışıyor; arşiv iptali ayrı bir yoldan yapılıyor~~ — Faz 4'te kapandı. `FileOperationsService.compressToPanels` / `extractArchive` / `splitFile` / `mergeFileParts` bunları ortak `_runAsJob` yardımcısıyla kuyruğa alır. Her işin kendi `CancelToken`'ı vardır; tekil iptal, tümünü iptal ve duraklatma ortak yoldan gelir (`archive_chunk_operation_scheduler_test.dart`). Koruma testindeki bilinen borç listesi artık boştur.
3. ~~Çoklu panel taşıması kendi "kopyala, sonra kaynağı sil" akışını kullanıyor; rename/mkdir kuyruğa girmiyor~~ — Faz 5'te kapandı. Çoklu panel kopyalama/taşıma tek iş olarak `FileOperationsService.transferToPanels` ile çalışır. Her hedef `_copyNow` ile kopyalanır; taşımada kaynak, tek panelli taşımayla aynı `_deleteMovedSources` ile silinir. Rename, klasör oluşturma ve dosya oluşturma hafif (`lightweight`) işlerdir (`panel_and_metadata_jobs_test.dart`, `lightweight_job_test.dart`).

Yeni bir ortak alt adım çıkarıldığında (ör. silme, doğrulama) koruma testine aynı biçimde "tek uygulama" kontrolü eklenir.

---

## 4. Hata, Teşhis ve Güvenlik 🔒

Bu bölümdeki tüm kurallar **mutlaktır** — kullanıcı tarafından istense bile, Bölüm 14'teki istisna prosedürü **bu bölüme uygulanamaz**.

- Ham/yanıltıcı altyapı hatası (ör. çözülmemiş stack trace, soket hata kodu) doğrudan kullanıcıya gösterilmez; her zaman `StorageException` modeline dönüştürülüp anlamlı mesajla sunulur.
- **Uzak hedef adresi/portu ile yerel geçici port her zaman ayrı tutulur** ve ayrı loglanır — ikisi karıştırılmaz.
- Hata kaydı en az şunları içerir: operasyon kimliği, provider, aşama (stage), hata sınıfı.
- **Parola, token ve yetkilendirme başlığı (auth header) hiçbir koşulda, hiçbir kullanıcı talebiyle loglanmaz, dosyaya yazılmaz veya ekrana basılmaz.** "Debug için göster", "hızlı test, sonra silerim" gibi gerekçeler dahil, istisnasız.
- Teşhis/diagnostic eklemek operasyon davranışını **değiştirmez** (yan etkisiz olmalı). Örn. WebDAV teşhisi gerçek uzak hedefi, yerel portu, parça durumu/sırası/boyutunu, aktarılan baytları, aşamayı, HTTP kodunu ve iptal/zaman aşımı/bağlantı-kesilmesi ayrımını ayrı ayrı kaydeder — ama bu kayıtlar da yukarıdaki parola/token yasağına tabidir.

---

## 5. Contract Test Suite (Zorunlu, Capability-Farkında) 🔒

Her `StorageProvider` implementasyonu **aynı soyut test setine** karşı çalıştırılmak zorundadır. Yeni bir adaptör eklenince veya mevcut biri değişince, bu test setinin o adaptöre karşı geçmesi **release/merge koşuludur**.

**Capability ile çelişki olmaması için zorunlu kural:** Bir test, ilgili `StorageCapabilities` bayrağı `false` olan bir provider için **anlamsızsa**, test sessizce atlanmaz ve zorla da geçirilmez — `skip` edilir ve **neden** atlandığı (hangi capability eksik) test raporunda açıkça görünür. "Capability `false` olduğu için atlandı" ile "capability `true` ama test başarısız oldu" birbirinden kesinlikle ayrı, karıştırılamaz iki durumdur.

```dart
// test/core/storage/storage_provider_contract_test.dart
abstract class StorageProviderContractTest {
  StorageProvider createProvider();
  Future<void> setUpFixture();   // test ortamı (fake sunucu/dizin) hazırlığı
  Future<void> tearDownFixture();

  void runContractTests() {
    group('Temel CRUD', () {
      test('list() var olan dizini doğru döner', () async { ... });
      test('stat() var olmayan path için StorageException(notFound) fırlatır', () async { ... });
      test('mkdir() + exists() tutarlı çalışır', () async { ... });
    });

    group('Transfer Davranışı', () {
      test('write() sırasında CancelToken tetiklenince stream hemen durur ve kaynak serbest kalır', () async { ... });
      test('read() büyük dosyada TransferProgress ilerlemesini doğru raporlar', () async { ... });

      test('resume destekleniyorsa yarım kalan transfer kaldığı yerden devam eder', () async { ... },
          skip: !provider.capabilities.supportsResume
              ? 'capability: supportsResume=false' : false);
    });

    group('Hata Modeli', () {
      test('erişim izni olmayan path StorageException(accessDenied) fırlatır', () async { ... });
      test('bağlantı koptuğunda StorageException(networkError) fırlatır, ham soket hatası sızmaz', () async { ... });
    });

    group('Path Normalizasyonu', () {
      test('normalizePath() platform farklarını (\\ vs /) doğru ele alır', () async { ... });
    });
  }
}

// Her adaptör için tek satırlık bağlama:
class LocalProviderContractTest extends StorageProviderContractTest { ... }
class FtpProviderContractTest extends StorageProviderContractTest { ... }
class SftpProviderContractTest extends StorageProviderContractTest { ... }
class WebDavProviderContractTest extends StorageProviderContractTest { ... }
class SmbProviderContractTest extends StorageProviderContractTest { ... }
```

**Kural:** Yeni bir adaptör eklenirken bu contract test sınıfı da **aynı commit/görev içinde** oluşturulur. "Önce kodu yazayım, testi sonra eklerim" kabul edilmez. Bir testi "capability yok" diyerek atlamak, o capability'yi `StorageCapabilities`'te gerçekten `false` işaretlemeden yapılamaz — yani atlama gerekçesi de kod seviyesinde doğrulanabilir olmalıdır, sözle ileri sürülemez.

---

## 6. Fake Provider + Fault Injection (Hızlı, Deterministik Test) 🔧

Gerçek FTP/SFTP/SMB sunucusuna karşı test yavaş ve kırılgandır. Günlük geliştirme döngüsünde **`FakeStorageProvider`** kullanılır:

```dart
class FakeStorageProvider implements StorageProvider {
  Duration? artificialLatency;
  int failAfterBytes = -1;        // transfer ortasında kopma simülasyonu
  bool dropConnectionOnCancel = false;
  StorageCapabilities capabilities = StorageCapabilities.full();
  // bellek içi dosya ağacı ile çalışır, gerçek I/O yok
}
```

Bununla şu senaryolar **saniyeler içinde, deterministik** test edilir:
- Local → Fake(latency=500ms) kopyalama ortasında kullanıcı iptal ediyor
- Fake(FTP-benzeri davranış) → Fake(WebDAV-benzeri davranış) arası transfer, kaynak transfer ortasında kopuyor
- `MultiPanelTransferCoordinator`'ın ağaç yenileme (tree refresh) davranışı
- FIFO/kilit sırası, tekil iptal ve tümünü iptal, geçerli durum geçişleri (Bölüm 3'teki durum listesi)

Gerçek protokol sunucularına (Docker: `vsftpd`, `atmoz/sftp`, `dperson/samba`, bir WebDAV container) karşı test **her commit'te değil**, haftalık/nightly "gerçeklik kontrolü" olarak çalıştırılır.

**Önemli ve kasıtlı sonuç (sürpriz olmasın diye):** Bu, günlük görevlerde protokolle ilgili bir değişikliğin neredeyse her zaman *"FakeStorageProvider ile doğrulandı, gerçek sunucuyla doğrulanmadı"* şeklinde raporlanacağı anlamına gelir. Bu bir eksiklik değil, Bölüm 10'daki dürüstlük kuralının doğal sonucudur — asistan bunu "tamamen doğrulandı" gibi sunmaz.

---

## 7. Capability Flags — "Hepsi Aynı Davranır" Varsayımı Yasak 🔧

Her protokolün gerçek kısıtları farklıdır (SMB resume desteklemeyebilir, FTP paralel bağlantıyı sınırlı destekler, cloud sağlayıcıların rate limit'i vardır). Bu örtük varsayılmaz, açıkça modellenir:

```dart
class StorageCapabilities {
  final bool supportsResume;
  final bool supportsRename;
  final bool supportsServerSideCopy;
  final int maxConcurrentTransfers;
  final bool supportsWatch; // dosya sistemi değişikliklerini dinleme
}

abstract interface class StorageProvider {
  StorageCapabilities get capabilities;
  // ...
}
```

**Kural:** `Coordinator`/`Service` katmanı bir protokolün belirli bir özelliği desteklediğini varsaymaz; her zaman `provider.capabilities.xyz` kontrol eder. Yeni bir adaptör eklerken bu capability'ler dürüstçe doldurulur — "şimdilik hepsi true" kabul edilmez. Bölüm 5'teki contract test suite, bu capability'lere göre hangi testlerin atlanacağını otomatik belirler; capability tanımı ile test davranışı arasında asla tutarsızlık olmaz.

---

## 8. Paket/Import Sınırları — Ayrı, Planlı Bir Girişim 🔧

Mümkünse protokol adaptörleri ayrı Dart paketlerine taşınır (`packages/storage_core`, `packages/storage_ftp`, `packages/storage_sftp` ...), UI/Controller katmanı yalnızca `storage_core`'a bağımlı olur. Bu, import yasağından daha güçlü bir sınırdır çünkü yanlış bağımlılık `pubspec.yaml` seviyesinde bile mümkün olmaz.

**Bu, başlı başına geniş kapsamlı bir mimari taşıma işidir ve Bölüm 1'deki "tek/küçük görev" ile Bölüm 13'teki "görev dışı toplu refactor yasağı" kapsamındadır.** Asistan bunu:
- kullanıcı **açıkça ve ayrıca** bu taşımayı talep etmeden başlatmaz,
- başka bir görev sırasında "madem buradayım" mantığıyla genişletmez,
- talep edilirse bile tek seferde değil, paket paket, her adımdan sonra mevcut testler geçecek şekilde kademeli yapar.

Bu henüz yapılmadıysa, asistan günlük işlerde bunun yerine en azından `custom_lint` ile şu kuralı önerir/uygular: `lib/features/shell_adaptive/` ve `lib/features/file_operations/` içinde protokol kütüphanesi importu CI'da analyzer hatası olarak işaretlenir. Bu, paket ayrımına göre çok daha küçük/düşük riskli bir adımdır ve tek başına bir görev olarak yapılabilir.

---

## 9. Yeni Protokol/Adaptör Ekleme Prosedürü 🔧

1. `StorageProvider` arayüzünü implemente et, **hiçbir mevcut metodun imzasını değiştirme** (değiştirmen gerekiyorsa önce Bölüm 1'deki "sözleşme değişikliği" sürecini uygula).
2. `StorageCapabilities`'i dürüstçe doldur.
3. O adaptöre özel `XxxProviderContractTest` sınıfını yaz, Bölüm 5'teki tam seti (capability'ye göre atlananlar dahil) çalıştır.
4. `StorageProviderRegistry`'ye kaydet.
5. `FakeStorageProvider` ile en az bir cross-provider transfer senaryosunu (bu yeni protokolden Local'e, Local'den bu protokole) entegrasyon testine ekle.
6. Ancak bundan sonra UI'da (bağlantı ekleme ekranı, panel drive bar) **son kullanıcıya görünür** hale getir.

**Geliştirme sırasında hızlı manuel deneme için:** Adım 3-5 tamamlanmadan UI'da hiçbir şey göstermek zorunlu değil demek, elle test etmenin de yasak olduğu anlamına gelmez. Asistan, geliştirme sırasında debug amaçlı bir `kDebugMode`/dev-flag ile korunan, **release build'de derlenmeyen** geçici bir giriş noktası ekleyebilir. Bu, Adım 6'daki kullanıcıya-görünürlük kapısını gevşetmez; yalnızca geliştiricinin kendi test etme hızını artırır ve release'e asla sızmaz.

---

## 10. Test ve Doğrulama Disiplini 🔒

- Mevcut testler **silinmez, atlanmaz veya gerekçesiz zayıflatılmaz.** (Capability'ye bağlı, gerekçeli ve kod-seviyesinde doğrulanabilir skip — Bölüm 5 — bu kuralın istisnası değil, tanımlı bir parçasıdır.) Başarısız bir test yeni davranışa otomatik uydurulmaz.
- Hata düzeltmesinde mümkünse **önce yeniden üretim (reproduction) testi** eklenir, sonra düzeltme yapılır.
- Protokol değişikliğinde ilgili provider ve scheduler testleri; platform değişikliğinde ilgili derleme ve ortak testler çalıştırılır.
- **Derleme (compile) başarısı çalışma testi değildir.** Gerçek cihaz/sunucu testi olmadan "doğrulandı" denmez; çalıştırılmayan test, platform veya servis **"doğrulanmadı"** diye açıkça raporlanır — varsayım olarak "çalışır" denmez. (Bölüm 6'daki not: protokol işlerinde bu çoğunlukla "fake ile doğrulandı, gerçek sunucuyla doğrulanmadı" anlamına gelir — bu beklenen, dürüst bir sonuçtur.)
- Değiştirilen adaptörün Contract Test Suite'i (Bölüm 5) çalıştırılır; `StorageProvider` arayüzü veya ortak modeller değiştiyse **tüm adaptörlerin** contract testleri çalıştırılır, sadece değişen adaptörünki değil.
- `FakeStorageProvider` ile yazılmış entegrasyon testleri (Navigation/Copy/Cancel/Backgrounding akışları) çalıştırılır.

---

## 11. Zorunlu Uygulama Sırası 🔒

1. İlgili kodu ve testleri oku; beklenen davranışı yaz.
2. Hata düzeltmesiyse önce yeniden üretim testi ekle.
3. En küçük üretim (production) değişikliğini yap.
4. İlgili test, regresyon, analiz, biçim kontrolü ve uygunsa platform derlemesini çalıştır.
5. Diff'i ilgisiz değişiklikler için incele; sonucu ve doğrulanmayan kısımları açıkça raporla.

---

## 12. Aktif Uygulama Planı 🔧

Tek aktif plan, kullanıcının belirttiği plan belgesidir (örn. `DUZELTILMIS_UYGULAMA_PLANI.md`). Teslimatlar sırayla uygulanır; bir teslimatın çıkış koşulları sağlanmadan sonraki teslimata geçilmez. Plan belgesinin güncel konumunu/adını kullanıcıdan teyit et, varsayma.

---

## 13. Yasaklı Davranışlar

- 🔒 "Hızlı çözüm" için UI katmanına doğrudan protokol kütüphanesi importu eklemek.
- 🔒 Test yazmadan veya çalıştırmadan bir değişikliği "tamamlandı"/"doğrulandı" olarak raporlamak.
- 🔒 Hata yakalayıp sessizce yutmak (`catch (e) {}`) — her hata ya `StorageException`'a dönüştürülür ya da yeniden fırlatılır.
- 🔒 Parola/token/auth header'ı herhangi bir biçimde loglamak, yazdırmak veya göstermek (Bölüm 4).
- 🔒 Test silmek, gerekçesiz atlamak (`skip`) veya zayıflatmak — Bölüm 5'teki capability-tabanlı, kod-seviyesinde doğrulanabilir skip hariç.
- 🔧 Bir provider'ı düzeltirken sözleşmeyi (arayüzü) sessizce genişletip diğer adaptörlerde test etmeden bırakmak.
- 🔧 Platforma özel geçici çözümü (`if (Platform.isWindows)`) ortak katmanlara sızdırmak; dağınık, tekrar eden platform koşulları eklemek.
- 🔧 Birden fazla sorumluluğu (örn. hem UI state hem transfer mantığı) tek bir sınıfa eklemek; katman sınırları her zaman korunur.
- 🔧 Görev dışı toplu refactor yapmak (Bölüm 8'deki paket ayrımı dahil, ayrıca talep edilmedikçe).
- 🔧 İkinci bir operasyon kuyruğu veya UI'da ayrı/bağımsız bir "gerçek durum" (state of truth) oluşturmak.
- 🔧 Bir provider'a özgü sorunu, ortak koda protokol koşuluyla (`if (provider is FtpProvider)` gibi) taşımak.
- 🔧 İzinsiz, kırıcı (breaking) ortak sözleşme değişikliği yapmak.

---

## 14. Bu Belgeyle Çelişen Bir Talep Geldiğinde

**Önce kontrol et:** Çelişen kural 🔒 mu, 🔧 mu?

- **🔒 ise:** Asistan isteği uygulamaz. Hangi kuralın neden mutlak olduğunu (veri bütünlüğü, güvenlik, kaynak sızıntısı vb.) kısaca açıklar ve kuralı koruyan bir alternatif sunar. Kullanıcı ısrar etse dahi uygulanmaz — bu, "kullanıcının açık talimatı önceliklidir" ilkesinin **istisnasıdır** ve bilhassa bu yüzden vardır.
- **🔧 ise:** Asistan isteği reddetmez; önce hangi kuralın esnetileceğini ve doğuracağı somut riski (regresyon, test edilemezlik, gelecekte izlenemeyen borç) açıkça belirtir, kuralı koruyan bir alternatif sunar. Kullanıcı yine de ısrar ederse uygular, ama ihlali kod içinde bir yorumla (`// ARCH-EXCEPTION: <kural> — <kullanıcı onayı/tarih> — <neden>`) işaretler ki sonradan iz sürülebilsin.

---

## 15. Çoklu Model Yönlendirme (Codex / çoklu ajan ortamları için) 🔧

Bu bölüm, birden fazla alt-ajan/model arasında iş dağıtabilen ortamlar (ör. Codex) için geçerlidir. Tek ajanlı ortamlarda (ör. tek bir Claude/Antigravity oturumu) bu bölüm bilgi amaçlıdır, uygulanamaz kısımları atlanır.

Birincil ajan nihai karar vericidir ve orkestrasyon için en üst seviye modeli kullanır. Kullanıcıların normal işler için model seçmesi gerekmez; delegasyon faydalıysa iş otomatik yönlendirilir.

- **Standart uygulama işi** (koordineli özellikler, iş mantığı, entegrasyonlar, state yönetimi, debugging, orta ölçekli refactor) → orta seviye bir "worker" modele.
- **Açık, tekrarlı, düşük riskli, kolay test edilebilir iş** (boilerplate, DTO, mapper, lokalizasyon, fixture, mock, mekanik düzenleme, basit testler) → daha düşük maliyetli bir "worker" modele.
- **Karmaşık, belirsiz, mimari, modüller-arası, yıkıcı, güvenlik-hassas, eşzamanlılık-hassas, migrasyon veya yüksek veri kaybı riski taşıyan kararlar** → mimar/architect rolündeki modele.
- **Geniş değişikliklerden önce**, repo sahipliği/çalışma yolları/bağımlılıklar netleşmemişse → salt-okunur bir keşif (explorer) ajanına; keşif salt-okunur kalır.
- **Sınırlı kapsamlı test üretimi ve hata sınıflandırması** → test ajanına; karmaşık/yüksek riskli test işi üst seviyeye yükseltilir.
- **İnceleme (review)** yalnızca geniş veya yüksek riskli değişiklikler ve kritik doğruluk/güvenlik/eşzamanlılık/migrasyon/yıkıcı-işlem/veri-kaybı incelemesi için kullanılır; inceleme salt-okunur kalır.

Her anlamlı aşama için karmaşıklık, risk, belirsizlik ve kapsam tahmin edilir. Basit iş düşük maliyetli modele, normal koordineli iş orta seviyeye, zor/yüksek riskli kararlar üst seviyeye yönlendirilir. Bu katı bir puanlama formülü değil, bir yargı rehberidir.

Karmaşıklık/belirsizlik/kapsam/risk arttıkça alt seviyeden üst seviyeye yükseltme (escalate) yapılır; üst seviye mimari kararı netleştirdikten sonra sınırlı uygulama işi tekrar alt seviyeye indirilir (de-escalate). Birincil ajan sonuçları bütünleştirir ve gerektiğinde kritik son kontrolleri yapar.

Bağımsız keşif/test/analiz/uygulama işleri, aynı dosyaları düzenlemeyecekse ve hız kazancı belirginse paralelleştirilir. Birleşme çakışması yaratacak paralel yazma-ağırlıklı işten kaçınılır. Delege edilen iş beklenir, bütünleştirilir, orantılı doğrulama çalıştırılır ve tek, konsolide bir sonuç raporlanır.

Delegasyon maliyeti faydasını aşacaksa küçük işler doğrudan tamamlanır. Kullanıcının belirli bir model/ajan adı vermesi, otomatik yönlendirmeye her zaman önceliklidir.

Tercih sırası her zaman: doğruluk, güvenlik, kullanıcı gereksinimleri, yeterli olan en düşük maliyetli model, sonra hız.
