# Fir File Manager — Mimari Katmanlar ve İş Akışları (Workflow.md)

Bu belge, Fir File Manager'ın mevcut sistem mimarisini, katmanlar arası bağımlılıkları, protokol adaptörlerinin durumunu ve temel işlem akışlarını (Navigation, Copy, Cancel, Backgrounding) ayrıntılı olarak belgeler.

---

## 1. Katmanlı Sistem Mimarisi (Architectural Layers)

Uygulama, sorumlulukların ayrıldığı 6 ana katmandan oluşmaktadır:

```
┌────────────────────────────────────────────────────────────────────────┐
│ 1. SUNUM KATMANI (Presentation Layer / Flutter UI)                     │
│    DualPaneShell | FilePanel | PanelPathBar | PanelDriveBar            │
│    FloatingOperationMiniBox (Arka Plan) | ContextMenu                  │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │ Riverpod State & Notifiers
┌───────────────────────────────────▼────────────────────────────────────┐
│ 2. PANEL & ÇALIŞMA ALANI KONTROLCÜLERİ (Controllers & Workspace)       │
│    PanelController | PanelWorkspace | PanelState                       │
│    RecentService | BookmarksRepository                                 │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │ Komutlar & Talepler
┌───────────────────────────────────▼────────────────────────────────────┐
│ 3. TRANSFER & OPERASYON MOTORU (Transfer & Operation Engine)           │
│    MultiPanelTransferCoordinator | MultiPanelSyncCoordinator           │
│    FileOperationsService | OperationScheduler                          │
│    Tokenlar: CancelToken | PauseToken                                  │
└───────────────────────────────────┬────────────────────────────────────┘
                                    │ Soyut Sözleşme (Interface)
┌───────────────────────────────────▼────────────────────────────────────┐
│ 4. DEPOLAMA SOYUTLAMA SÖZLEŞMESİ (Storage Abstraction Contract)        │
│    StorageProvider (IStorageService)                                   │
│    Modeller: FileEntry | TransferProgress | StorageException           │
└───────────────────────────────────▲────────────────────────────────────┘
                                    │ Üretim & Yönetim
┌───────────────────────────────────┴────────────────────────────────────┐
│ 5. FABRİKA VE KAYIT KATMANI (Factory & Registry Layer)                 │
│    StorageProviderRegistry (storageProviderRegistryProvider)           │
│    ConnectionRepository | AppDatabase (SQLite)                         │
└───────────────────────────────────▲────────────────────────────────────┘
                                    │ Adaptör Implementasyonları
┌───────────────────────────────────┴────────────────────────────────────┐
│ 6. PROTOKOL VE PLATFORM ADAPTÖRLERİ (Protocol Adapters / Drivers)      │
│    ┌──────────────┬──────────────┬──────────────┬──────────────┐       │
│    │ LocalProvider│ FtpProvider  │ SftpProvider │WebDavProvider│       │
│    ├──────────────┼──────────────┼──────────────┼──────────────┤       │
│    │ SmbProvider  │ GDriveProvider│OneDriveProv. │DropboxProv.  │       │
│    └──────────────┴──────────────┴──────────────┴──────────────┘       │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Katmanların Görevleri ve Kod Referansları

### Katman 1: Sunum Katmanı (Presentation UI)
- **Konum:** `lib/features/shell_adaptive/`
- **Temel Bileşenler:**
  - `DualPaneShell`: Çift panel kabuğu, aktif paneli, kısayolları ve operasyon bildirim alanını yönetir.
  - `FilePanel`: Dosya listesini, sanal liste kaydırmayı (virtualization), çift tıklama ve seçimleri yönetir.
  - `PanelPathBar`: Breadcrumb (parça parça yol) ve elle yazılabilir adres çubuğu.
  - `PanelDriveBar`: Sürücüler çubuğu (Windows `C:\`, `Z:\`, Linux `/mnt`, aktif uzak bağlantılar).
  - `FloatingOperationMiniBox`: Arka plana küçültülen kopyalama işleminin sağ alt köşedeki mini widget'ı.
- **Kural:** UI asla `FTPConnect`, `Dio` veya `Process` sınıflarını doğrudan çağırmaz. Yalnızca `panelStorageProviderProvider(side)` üzerinden `StorageProvider` sözleşmesine konuşur.

### Katman 2: Kontrolcüler ve Çalışma Alanı (Controllers & Workspace)
- **Konum:** `lib/features/shell_adaptive/panel_controller.dart` & `file_operations_state.dart`
- **Görevler:**
  - `PanelController.navigate(panelId, path, {providerId})`: İlgili panelin yolunu ve sağlayıcısını günceller.
  - `_loadDirectory(panelId, path, showHidden)`: İlgili sağlayıcıdan `provider.list(path)` çağırarak dosyaları çeker.
  - `FileSystemWatcher`: Yerel disklerde dosya sistemi değişikliklerini dinler (ağ sürücülerinde devre dışı bırakılır).

### Katman 3: Transfer & Operasyon Motoru (Transfer Engine)
- **Konum:** `lib/features/file_operations/`
- **Temel Bileşenler:**
  - `MultiPanelTransferCoordinator`: Çoklu panel hedefli kopyalama/taşıma işlemlerini sırayla ve güvenle yürüten merkezi orkestratör.
  - `FileOperationsService`: Tekil kopyalama, silme, taşıma, parçalı transfer (chunking) ve doğrulama (hash verify) mantığı.
  - `OperationScheduler`: Kuyruk, kaynak kilidi, tekil iptal ve operasyon yaşam döngüsü (`queued`, `running`, `cancelling`, `completed`, `failed`).
  - `CancelToken` & `PauseToken`: Transfer anında soketleri kapatma ve duraklatma sinyalleri.

### Katman 4: Soyutlama Sözleşmesi (Storage Abstraction)
- **Konum:** `lib/core/storage/storage_provider.dart`
- **Tüm protokollerin uymak zorunda olduğu ortak metotlar:**
  ```dart
  abstract interface class StorageProvider {
    Future<void> connect();
    Future<void> disconnect();
    Future<List<FileEntry>> list(String path, [ListOptions? options]);
    Future<FileEntry> stat(String path);
    Stream<TransferProgress> read(String path, {CancelToken? cancelToken});
    Stream<TransferProgress> write(String path, Stream<List<int>> data, {CancelToken? cancelToken});
    Stream<TransferProgress> copy(String src, StorageProvider destProvider, String dest, {CopyOptions options, CancelToken? cancelToken});
    Future<void> move(String sourcePath, String destPath);
    Future<void> delete(String path);
    Future<void> mkdir(String path);
    Future<bool> exists(String path);
    Future<String> get homePath;
    String normalizePath(String path);
  }
  ```
- **Hata Modeli:** Tüm hatalar standart `StorageException` (kodlar: `notFound`, `accessDenied`, `networkError`, `timeout`, `alreadyExists`) olarak fırlatılır.

### Katman 5: Fabrika ve Kayıt Katmanı (Factory & Registry)
- **Konum:** `lib/core/storage/storage_provider_service.dart` & `lib/features/connections/`
- **`StorageProviderRegistry`:** Bağlantı profiline (`ConnectionProfile`) bakar; `type`'a göre ilgili sağlayıcıyı üretir, oturumunu açar ve havuzda saklar (`getOrCreate`).
- **`ConnectionRepository` & `AppDatabase`:** Kayıtlı bağlantıları SQLite veritabanında, şifreleri ise `FlutterSecureStorage` üzerinde saklar.

### Katman 6: Protokol ve Platform Adaptörleri
- **`LocalProvider`:** Dart `dart:io` tabanlı yerel dosya işlemleri, Windows sürücü harfleri (`C:\`, `Z:\`), macOS etiketleri, Linux izinleri.
- **`FtpProvider`:** `ftpconnect` kütüphanesi tabanlı FTP/FTPS istemcisi. Durumlu (Stateful) soket, `_navigateToFtpPath` koruması.
- **`WebDavProvider`:** `webdav_client` tabanlı HTTP/DAV istemcisi. Parçalı yükleme (.part), XML PROPFIND yanıtları.
- **`SftpProvider`:** `dartssh2` tabanlı SSH2/SFTP istemcisi.
- **`SmbProvider`:** `smb_connect` tabanlı Windows dosya paylaşımı (SMBv2/SMBv3).
- **Bulut Sağlayıcılar:** `GoogleDriveProvider`, `OneDriveProvider`, `DropboxProvider`.

---

## 3. Temel İş Akışları (Key Workflows)

### Akış 1: Dizin Gezinme Akışı (Directory Navigation)
```mermaid
sequenceDiagram
    autonumber
    actor User as Kullanıcı
    participant UI as FilePanel / PathBar
    participant PC as PanelController
    participant Registry as StorageProviderRegistry
    participant Provider as StorageProvider (FTP/WebDAV/Local)

    User->>UI: Klasöre çift tıklar (entry.path)
    UI->>PC: navigate(panelId, targetPath)
    PC->>Registry: getProviderForPanel(panelId)
    Registry-->>PC: StorageProvider örneği
    PC->>Provider: list(targetPath)
    Note over Provider: Protokol adaptörü kendi içinde<br/>yolu ve soketi hazırlar
    Provider-->>PC: List<FileEntry>
    PC->>UI: setEntries(panelId, entries) & setPath
    UI-->>User: Yeni klasör içeriği listelenir
```

### Akış 2: Dosya Kopyalama Akışı (Cross-Provider Transfer)
```mermaid
sequenceDiagram
    autonumber
    actor User as Kullanıcı
    participant UI as FileOperationsActions
    participant Coord as MultiPanelTransferCoordinator
    participant Service as FileOperationsService
    participant Src as Kaynak Provider (ör. FTP)
    participant Dest as Hedef Provider (ör. Local / WebDAV)
    participant Progress as OperationProgressProvider

    User->>UI: F5 / Kopyala tıklar
    UI->>Coord: execute(operation: copy, targetPanelIds)
    Note over Coord: 60 saniyelik ağaç yenileme<br/>timer'ı başlatılır
    Coord->>Service: copy(sourceProvider, entries, destProvider, destPath)
    Service->>Src: read(sourcePath, cancelToken)
    Src-->>Service: Stream<TransferProgress / Bytes>
    Service->>Dest: write(destPath, dataStream, cancelToken)
    Service->>Progress: setProgress(güncel bayt, dosya adı)
    Progress-->>UI: Mavi bant ve modal güncellenir
    Coord-->>UI: Transfer tamamlandı
    UI->>Dest: refresh(destPanelId)
```

### Akış 3: İptal ve Arka Plana Alma Akışı (Cancel & Backgrounding)
```mermaid
sequenceDiagram
    autonumber
    actor User as Kullanıcı
    participant UI as DualPaneShell (Progress Bar)
    participant MiniBox as FloatingOperationMiniBox
    participant Service as FileOperationsService
    participant Token as CancelToken

    alt Arka Plana Al
        User->>UI: "Arka Plana Al" ikonuna basar
        UI->>UI: setState(_isOperationMinimized = true)
        UI-->>MiniBox: Sağ altta FloatingOperationMiniBox belirir
        User->>MiniBox: "Ön Plana Al" basarsa eski haline döner
    else İptal Et (X Butonu)
        User->>UI: X butonuna basar
        UI->>Service: cancelOperation()
        Service->>Token: token.cancel()
        UI->>UI: setProgress(cancelled) & hemen modalı kapatır
        Token-->>Service: Veri akışı ve soket abort edilir
    end
```

---

## 4. Kararlılık İçin İzolasyon Kuralları (Hardening Rules)

Geliştirmelerde "birini yaparken diğerini bozmama" garantisi için uyulması zorunlu kurallar:

1. **Yol (Path) İzolasyonu:**
   - Asla ortak UI kodunda `path.split('\\')` veya doğrudan Windows sürücü kontrolü yapılmamalıdır.
   - Her yol dönüşümü ilgili sağlayıcının `provider.normalizePath(path)` veya `provider.joinPath(...)` fonksiyonuna devredilmelidir.
2. **Soket Durumu İzolasyonu:**
   - Stateful protokoller (FTP), dizin değişimlerini (`CWD`) kendi içinde takip etmeli; hata aldığında sessizce yutmayıp `StorageException` fırlatmalıdır.
3. **Stream ve İptal Garantisi:**
   - Her `read()` ve `write()` stream'i verilen `CancelToken.isCancelled` durumunda beklemeden soketi kapatmalı (`destroy()` / `abort()`) ve kaynakları bırakmalıdır.
4. **Tek Kuyruk Sahibi:**
   - Kuyruk ve durum yönetimi tek bir merkezdedir (`OperationScheduler`); UI veya provider'lar kendi bağımsız kuyruklarını oluşturamaz.

## 5. Transfer Performans Katmanı Eklentileri (v1.1.1 — Performans Seansı)

Bu bölüm, `TC-ISLETIM-UYGULAMA-PLANI.md` v2 performans fazlarında eklenen yeni fonksiyonları ve sözleşmelerini belgeler.

### 5.1 Sayfalı Toplama — `lib/core/storage/providers/cloud/paged_fetch.dart`
- **`collectAllPages<T>(first, hasMore, more)`**: Bulut listeleme isteklerini (Drive `pageToken`, OneDrive `@odata.nextLink`, Dropbox cursor) son sayfaya kadar döngüyle toplar. Sayfa başına callback (`more`) sonraki isteği üretir; `hasMore` duruma göre karar verir.
- **`PagedResult<T>`**: Bir sayfanın öğelerini ve sonraki sayfa imlecini taşır.
- **Amaç:** 200+ (Drive) / sonuç-limiti aşımında sessiz veri kaybını önler; `list()` ve `search()` artık tam ağacı döner.

### 5.2 Bulut Hata Sarımı (Katman 6 içi)
- **`GoogleDriveProvider.guardApiCall` / `guardApiCallError`**: `DetailedApiRequestError` → `StorageException` eşlemesi (404→`notFound`, 403→`accessDenied`, 401→`authFailed`, timeout→`timeout`, diğer→`networkError`); `StorageException` aynen geçilir.
- **`OneDriveProvider.graphError`**: Graph HTTP durum kodu + hata gövdesi → aynı standart eşleme.
- **`DropboxProvider.dropboxError`**: 409 gövde içeriğine göre `notFound`/`alreadyExists`; durum kodlarına göre standart sınıflar.
- **`_safeErrorMessage` / `_safeFailureMessage` (4 bulut adaptörü)**: Stream `catch`'lerinde `e.toString()` yerine standart mesaj üretir; ham hata Katman 6 dışına sızmaz (AGENTS §2.6), parola/token asla mesaja girmez (AGENTS §4).

### 5.3 Drive Resumable Upload
- `GoogleDriveProvider.write()` içinde `files.create/update` artık `uploadOptions: UploadOptions.resumable` kullanır; tek-pass `Stream<List<int>>` güvenlidir (uploader chunk'ları tamponlar), 5 MB üstü yüklemeler tek istek hatasıyla düşmez.

### 5.4 WebDAV Hata Sınıflandırması — `_classifyWebdavError`
- `WebdavProvider.stat()` eski davranışı her hatayı `notFound` sayıyordu. Yeni sınıflandırıcı: Dio timeout→`timeout`, 404→`notFound`, 401/403→`accessDenied`, `SocketException`/diğer→`networkError`. Kaynak yok ile ağ kopuşu artık ayrılır.

### 5.5 Envanterde Metadata Devri — `FileTreeInventoryService.visitDirectory(knownEntry:)`
- Alt dizinler, parent `list()` çıktısından gelen `FileEntry` metadata'sıyla gezilir; dizin başına ikinci bir `stat()` isteği atlanır (WebDAV'da 2×PROPFIND → 1×PROPFIND). Symlink dizinlerinde `knownEntry` resolve edilmiş hedefin entry'sidir.

### 5.6 Manifest İndeks Harcı — `_copyDirectoryFromManifest`
- Dosya başına `firstWhere` taraması (O(n²)) döngü öncesi tek seferlik `manifestIndexBySource` haritasına çevrildi; `_manifestFileForPath` yalnızca fallback olarak durur. 10k dosyada "hazırlık" CPU stall'ı kaldırıldı.

### 5.7 Yaprak Düzeyi Paralel Kopya (P2.1)
- **`lib/core/storage/parallel_transfer_capable.dart` — `ParallelTransferCapable`**: Provider'ın dosya-başı işlemlerinin durumsuz ve tam-buffer olmadığını belirten işaretleme arayüzü; `maxConcurrentLeafTransfers` limiti taşır. Yalnızca **LocalProvider (4)** ve **WebdavProvider (4)** uygular; FTP/SMB/SFTP (durumlu oturum), bulut adaptörleri (dosyayı tam RAM'e toplar) ve `ManualMultipartProvider` (sarmalayıcı) bilinçli olarak SERIAL kalır.
- **`lib/core/storage/continuous_progress_reporting.dart` — `ContinuousProgressReporting`**: Provider'ın aktarım boyunca her parça için ilerleme bildirdiğini (uzun sessiz aşaması olmadığını) belirten işaretleme arayüzü. İki uç da uyguluyorsa ortak `_transferLeaf`, `leafStallTimeout` (2 dk, duraklatma süresi sayılmaz) boyunca ilerleme gelmeyen dosyayı önce iptal eder, `leafStallGrace` (15 sn) içinde durmazsa beklemeyi bırakıp dosyayı "zaman aşımı" ile başarısız sayar; işlemin geri kalanı sürer. Uygulayanlar: **Local, SFTP, SMB**. FTP (`uploadFile` ilerleme vermez), WebDAV (PUT/MOVE sonunda sunucuyu sessizce bekler) ve tam-buffer bulut adaptörleri bilinçli olarak uygulamaz.
- **`TransferProgress.stage`**: Bayt akmazken süren aşamanın adı (ör. WebDAV "değişiklikleri yayınlanıyor", motorun "Hedef doğrulanıyor"). `copyWith` korur; başka bir sağlayıcının akışını saran sağlayıcı (Local → WebDAV) onu değiştirmeden iletir. Aşama değişikliği motorda 50 ms kısıtlamasına takılmadan hemen yayınlanır; arayüz `progressFileLine` ile "Aşama… • dosya" olarak gösterir. %100'de uzun süren her yeni bekleme bu alanla adlandırılır, dosya adının yerine yazılmaz.
- **`lib/core/utils/worker_pool.dart — runWithConcurrency<T>(items, limit, work)`**: Sınırlı eşzamanlı işçi havuzu; ilk hata rethrow edilir, başlamayan işler başlatılmaz.
- **`FileOperationsService._leafTransferConcurrency(src, dest)`**: İki provider limitinin minimumu; marker yoksa 1 (kanıtlanmış serial yol aynen korunur). Ortak koda protokol koşulu sızmaz — sadece arayüz sorgusu (AGENTS §2.1/§13).
- **`FileOperationsService._copyManifestLeavesConcurrently(...)`**: Limit > 1 ise yaprakları `_parallelLeafSizeLimit` (32 MB) eşiğiyle küçük (paralel) / büyük (serial) ayırır; ilerlemeleri tek stream'de birleştirir. **Bütünlük kuralı:** terminal `failed`/`cancelled` güncellemesi ancak TÜM in-flight kopyalar drain olduktan sonra yayılır — çağırının rollback'i canlı bir yazıyla yarışamaz (AGENTS §3). Her event `copyWith(currentFile:)` ile kendi dosyasına atanır (bayt muhasebesi interleaving'de doğru kalır).

### 5.8 Hedef Doğrulama Batch'leme (P4) — `FileTreeVerificationService.verifyTargets`
- Uzak hedefler parent dizin başına **tek `list()`** ile doğrulanır (WebDAV'da dosya başına stat = parent'ın tam PROPFIND'ıydı; %100 sonrası bekleme buradaydı). Batch listing hata verirse dosya-başı `stat()` yoluna düşer (`_verifySingleTarget`). Yerel hedefler eski `stat()` yolunu kullanır (ucuz syscall + platform hidden öznitelik semantiği). Semantik aynıdır: varlık + tip + symlink hedefi karşılaştırması.

> **Doğrulama durumu:** Tümü `FakeStorageProvider`/`MockStorageProvider` tabanlı testlerle doğrulandı (test/core/storage, test/features/file_operations; 445 test). Gerçek WebDAV/bulut sunucusu karşılaştırması (Docker fixture) yapılmadı — performans kazançları gerçek ortamla henüz **doğrulanmadı** (AGENTS §10).

