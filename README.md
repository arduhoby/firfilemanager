# Fir File Manager

🇹🇷 [Türkçe için aşağıya kaydırın](#türkçe)

![Fir File Manager on macOS: two panels, the action bar and the progress panel](docs/images/screenshot.png)

Fir File Manager is a modern, cross-platform dual-pane file manager built with Flutter. It aims to provide an aesthetic, seamless, and productive file management experience with robust functionality.

## Features

- **Adaptive Dual-Pane Shell**: Two-pane interface for highly efficient file navigation and operations.
- **Fir SmartSync**: Compares both panels by name, size, and modification time; provides color-coded table/card previews with per-file overrides; and saves named manual, one-time, daily, or weekly jobs with run history. Scheduled execution uses systemd user timers on Linux, Task Scheduler on Windows, and Android alarms with foreground notifications.
- **Interactive Open With & Recents**: Offers an OS-native or customized application picker to open any file, alongside intelligent caching for **Recent Folders, Files, and Applications** for rapid workflow navigation.
- **Rich Media Feedback**: Features stunning glass-morphism progress bars, **animated flying file icons** across the screen, and custom **sound effects toggleable via settings** (e.g. paper crumple on delete, swoosh on copy/move).
- **Extensive File Operations**: Seamlessly Copy, Cut, Paste, Rename, Move, and Delete files and directories.
- **Drag & Drop Support**: Move files effortlessly between panels with drag and drop capabilities.
- **Keyboard Shortcuts & Clean UI**: Fully keyboard navigable for power users (F5 for Copy, F6 for Move, Cmd+C/Cmd+V, etc.) with custom hover-animated buttons built from state-of-the-art design systems.
- **Multi-Protocol Support**: Built-in abstractions for Local, FTP, SFTP, WebDAV (Nextcloud), SMB, and Cloud Storage (Google Drive, OneDrive, Dropbox) filesystems.
- **Fast Transfers**: Paged cloud listings, single-request directory scans, small-file parallel copy (Local/WebDAV), and batched post-transfer verification keep large trees responsive (v1.1.1).
- **Built-in Server Mode**: Share your files over FTP and WebDAV from the app; the shared password is remembered across restarts via the platform keystore, and credentials are never written to logs (v1.1.2).
- **Customizable Look**: Material 3 theme in Fir turquoise with light and dark modes; per-drive and per-connection icons and colors shared by the drive bar and the sidebar; separate font family and size for menus and the file list, chosen from the fonts installed on the computer (v1.3.0).
- **Clear Progress Panel**: Shows the route (source → target), the current phase (preparing, copying, verifying) and the current file, and keeps one steady height during a copy (v1.3.0–v1.3.1).
- **Reliable Copies**: Folders are created before their files are sent, and a folder that cannot be created stops the copy with its real reason. A WebDAV folder that the server keeps locked for a moment (HTTP 423) is retried instead of stopping the copy. Server errors are shown in plain words (v1.3.1).
- **Large Folder Copies**: Symbolic links and special files are skipped and listed instead of stopping the copy. A dropped WebDAV connection is retried. WebDAV uploads folders of many small files much faster (v1.3.2).
- **Assistant (optional)**: Ask for file work in your own words; every action is shown on a card to confirm first. It copies, moves, renames, zips and unzips, finds files, saves sync jobs, prepares connections and changes settings. When it cannot do something, it says why and what to do instead. It answers with a model you choose: one from [Ollama](https://ollama.com) or [LM Studio](https://lmstudio.ai) on this computer, or Claude or an OpenAI-compatible service with your own key. A model that runs on this computer sends nothing to the internet. A service on the internet needs your permission before it gets any data, and another one before it may act. Keys are stored encrypted (v1.5.0).

## Getting Started

1. Ensure you have the [Flutter SDK](https://flutter.dev/docs/get-started/install) installed.
2. Clone this repository.
3. Copy `lib/env.dart.example` to `lib/env.dart`. You can add your API keys inside this file if needed.
4. Run `flutter pub get` to install dependencies.
5. Run `flutter run -d macos` (macOS recommended for optimal desktop experience).

---

# Türkçe

Fir File Manager, Flutter ile geliştirilmiş modern, çok platformlu ve çift panelli (dual-pane) bir dosya yöneticisidir. Amacı; estetik, akıcı ve verimli bir dosya yönetim deneyimi sunmaktır.

## Özellikler

- **Çift Panelli Arayüz (Dual-Pane Shell)**: Dosyalar arasında gezinmeyi ve dosya taşıma/kopyalama işlemlerini inanılmaz derecede hızlandıran çift panel düzeni.
- **Fir SmartSync**: Panelleri ad, boyut ve değiştirilme tarihine göre karşılaştırır; renkli tablo/kart önizlemesi ve dosya bazlı seçim sunar. Adlandırılmış görevler elle, bir kez, günlük veya haftalık çalıştırılabilir; sonuç geçmişi tutulur. Zamanlama Linux'ta systemd kullanıcı zamanlayıcısı, Windows'ta Görev Zamanlayıcı ve Android'de bildirimli alarm altyapısını kullanır.
- **Akıllı Geçmiş ve Şununla Aç**: Dosyaları açmak için yerel işletim sistemi uygulamalarını veya özelleştirilmiş uygulama seçiciyi kullanır. Gezinme alışkanlıklarınızı takip ederek **Son Kullanılan Dosyalar, Klasörler ve Uygulamalar** için hızlı kısayollar sunar.
- **Görsel ve İşitsel Geri Bildirim**: Dosya transferleri sırasında alt kısımda beliren "Glassmorphism" tasarımlı işlem merkezine ek olarak, ekranda paneller arası **uçan şık dosya ikonları** görünür. Ayarlardan kapatılabilen tatmin edici ses efektleri eşlik eder.
- **Kapsamlı Dosya İşlemleri**: Kopyalama, kesme, yapıştırma, yeniden adlandırma, taşıma ve silme gibi tüm klasik dosya işlemlerini destekler.
- **Sürükle & Bırak (Drag & Drop)**: Paneller arasında dosyaları farenizle rahatça sürükleyip bırakabilirsiniz.
- **Klavye Kısayolları ve Modern Arayüz**: Gelişmiş kullanıcılar için tamamen klavye ile yönetilebilir yapı (F5 Kopyalama, F6 Taşıma, Cmd+C/Cmd+V vb.) ve Uiverse tabanlı modern animasyonlu butonlar.
- **Çoklu Protokol**: Yerel (Local), FTP, SFTP, WebDAV (Nextcloud), SMB ve Bulut Depolama (Google Drive, OneDrive, Dropbox) dosya sistemleri için esnek altyapı destekleri içerir.
- **Hızlı Transferler**: Sayfalı bulut listelemeleri, dizin başına tek istekli tarama, küçük dosyalarda paralel kopyalama (Local/WebDAV) ve toplu aktarım-sonrası doğrulama ile büyük ağaçlarda akıcı deneyim (v1.1.1).
- **Yerleşik Sunucu Modu**: Dosyalarınızı uygulama içinden FTP ve WebDAV ile paylaşın; paylaşım şifresi platform anahtar deposunda saklanarak yeniden başlatmalarda hatırlanır ve bilgiler asla loglara yazılmaz (v1.1.2).
- **Kişiselleştirilebilir Görünüm**: Fir turkuazında açık ve koyu Material 3 teması; sürücü çubuğu ve kenar çubuğunda ortak kullanılan, her sürücü ve bağlantı için ayrı seçilebilen ikon ve renk; menüler ve dosya listesi için bilgisayarda yüklü fontlar arasından ayrı yazı tipi ve punto (v1.3.0).
- **Anlaşılır İlerleme Paneli**: Rotayı (kaynak → hedef), o anki aşamayı (hazırlık, kopyalama, doğrulama) ve o anki dosyayı gösterir; kopyalama boyunca yüksekliği sabit kalır (v1.3.0–v1.3.1).
- **Güvenilir Kopyalama**: Klasörler, içindeki dosyalar gönderilmeden önce oluşturulur; oluşturulamayan klasör kopyayı gerçek nedeniyle durdurur. Sunucunun bir anlığına kilitli tuttuğu WebDAV klasörü (HTTP 423) kopyayı durdurmaz, yeniden denenir. Sunucu hataları anlaşılır bir dille gösterilir (v1.3.1).
- **Büyük Klasör Kopyası**: Sembolik linkler ve özel dosyalar kopyayı durdurmaz; atlanır ve listelenir. Kopan WebDAV bağlantısı yeniden denenir. Çok sayıda küçük dosyalı klasörler WebDAV'a çok daha hızlı gönderilir (v1.3.2).
- **Asistan (isteğe bağlı)**: Dosya işini kendi cümlelerinizle istersiniz; her işlem önce onay kartında gösterilir. Kopyalar, taşır, yeniden adlandırır, sıkıştırır ve arşiv açar, dosya arar, eşitleme işi kaydeder, bağlantı hazırlar ve ayar değiştirir. Yapamadığı bir istekte nedenini ve ne yapılabileceğini söyler. Cevabı sizin seçtiğiniz model verir: bu bilgisayardaki [Ollama](https://ollama.com) ya da [LM Studio](https://lmstudio.ai) modeli veya kendi anahtarınızla Claude ya da OpenAI uyumlu bir hizmet. Bu bilgisayarda çalışan model internete bir şey göndermez. İnternetteki hizmet, veri almak için sizden izin ister; işlem yapmak için ayrıca izin ister. Anahtarlar şifreli saklanır (v1.5.0).

## Başlangıç

1. [Flutter SDK](https://flutter.dev/docs/get-started/install) kurulumunu yapın.
2. Projeyi bilgisayarınıza indirin (clone).
3. `lib/env.dart.example` dosyasının bir kopyasını oluşturup adını `lib/env.dart` yapın. Gerekirse Google Drive API anahtarlarınızı bu dosyaya yazabilirsiniz.
4. Bağımlılıkları yüklemek için `flutter pub get` komutunu çalıştırın.
5. `flutter run -d macos` komutu ile uygulamayı başlatın (En iyi masaüstü deneyimi için macOS önerilir).
