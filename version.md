# Sürüm Geçmişi — Fir File Manager

> Kural: her oturum sürümün yama numarasını +1 büyütür. Görünür sürüm `pubspec.yaml`
> içindedir ve **Ayarlar → Sürüm** satırında gösterilir.

## v1.5.1 (2026-12-28) — Açılıştaki Veritabanı Hatası

**Hata:** Uygulama açılışta "table connection_credentials already exists" hatası verip veritabanını açamıyordu. Eski bir sürüm aynı veritabanını açınca şema numarasını geri çekiyor, yeni sürüm de var olan tabloyu yeniden oluşturmaya çalışıyordu. Artık var olan tablo kabul ediliyor; kayıtlı bağlantılar, ayarlar ve şifreler korunuyor.

**Doğrulanmayan:** Windows'ta "herkes için" kurulumla denenmedi. macOS ve Linux'ta denenmedi.

## v1.5.0 (2026-12-19) — Asistan Senin Modelinle

**Değişen:** Uygulama artık kendi yapay zekâ modelini ve sunucusunu taşımıyor, model de indirmiyor. Asistan, seçtiğin modelle çalışıyor:
- Bu bilgisayardaki **Ollama** ya da **LM Studio**'nun bir modeli.
- **Claude** ya da **OpenAI uyumlu** herhangi bir hizmet; adresini ve anahtarını kendin eklersin. Hizmet kaydedilmeden önce denenebilir.

**1.4.x'ten güncelleyenler:** Uygulamanın kendi modelini kullanıyorsan asistan senden yeni bir model seçmeni ister. Eskiden indirilen 2,7 GB'lık dosya kendiliğinden silinmez; Ayarlar → Asistan'daki "Sil" düğmesiyle kalıcı olarak silebilirsin. Kendi seçtiğin model dosyasına dokunulmaz.

**İzinler:** İnternetteki bir hizmet, sen izin vermeden hiçbir veri almaz. Bilgisayarında işlem yapmak için ayrıca izin ister. İki izin de Ayarlar'dan geri alınır.

**Anahtarlar:** Şifreli saklanır, günlüğe yazılmaz ve yalnızca HTTPS adrese gönderilir.

**İlk açılış:** Asistan sorusu artık indirme önermiyor. Model yoksa üç yol anlatılıyor; kurulu ama kapalı Ollama "Aç" düğmesiyle açılıyor.

**Paketler:** `llama-server` çıktı; Mac uygulaması yaklaşık yarı boyuta indi.

**Doğrulanmayan:** LM Studio, Bionic, Ollama'nın bulut modelleri ve anahtar isteyen hizmetler gerçek kurulum ya da gerçek anahtarla denenmedi; sahte sunucularla test edildi. Windows'ta Ollama ile cevaplar testlerle denendi, uygulama penceresinde elle denenmedi. Linux'ta hiç denenmedi. Küçük modeller hata yapabilir: onay kartındaki dosya, gün ve tarihi denetle.

## v1.4.4 (2026-12-17) — Kopya Hemen Başlar

**Hata:** Klasör kopyası, hedefte bütün klasör ağacını oluşturmadan tek bir dosyayı kopyalamaya başlamıyordu. USB (FAT) diskte binlerce klasör dakikalar sürdüğü için ilerleme %0–2'de bekliyor, uygulama durmuş gibi görünüyordu. Artık her dosya yalnızca kendi klasörünün oluşmasını bekliyor; kopya hemen başlıyor. Boşta bekleyen kopyalama işçileri de artık sürekli işlemci harcamıyor.

**Silme yüzdesi:** Silme ilerlemesi artık bayta göre değil, silinen öğe sayısına göre gösteriliyor. Önceden çok dosyalı bir klasörde %100 görünürken silme sürüyordu.

**Doğrulanmayan:** Gerçek USB diskte yeni sürümle denenmedi. FAT disk binlerce küçük dosyada yine yavaştır; fark, ilerlemenin baştan görünmesidir.

## v1.4.3 (2026-12-17) — USB'ye Kopyalarken Donma

**Hata:** USB (FAT) diske çok dosyalı bir klasör kopyalanırken pencere donuyordu. Hedef klasörler ekranı çizen iş parçacığında, bekleyerek oluşturuluyordu; bu disklerde her klasör oluşturma yavaş olduğu için arayüz o süre boyunca hiç güncellenmiyordu. Klasör oluşturma, dosya bilgisi okuma ve listeleme artık arayüzü bekletmiyor. Bir test bunu koruyor.

**Doğrulanmayan:** Gerçek USB diskte yeni sürümle denenmedi. FAT disk çok sayıda küçük dosyada yine yavaştır; düzeltme kopyayı hızlandırmaz, pencerenin donmasını önler.

## v1.4.2 (2026-12-17) — USB Silme ve Hata Çubuğu

**Hatalar:**
- USB (exFAT/FAT) diskte klasör silme, macOS'un dosyayla birlikte kendisi sildiği gizli `._` dosyasında "bulunamadı" hatasıyla duruyordu. Artık zaten kaybolmuş bir dosya silinmiş sayılıyor; başka hatalar silmeyi yine durduruyor.
- "Asistana sor" düğmeli kırmızı hata çubuğu ekranda kalıyor, kapatılamıyordu. Artık birkaç saniye sonra kendiliğinden kapanıyor ve bir kapatma düğmesi var.

**Doğrulanmayan:** USB düzeltmesi sahte sağlayıcıyla test edildi; gerçek USB diskte denenmedi.

## v1.4.1 (2026-12-17) — Asistan: Sebep ve Yol

**Yapamadığında söyler ve yol gösterir:**
- Her ret kartı nedeni ve altında ne yapılabileceğini gösterir.
- Bulunamayan bir ad için yakındaki benzer adları önerir ("Bunu mu demek istedin: ~/proje/firfilemanager5").
- Dosya silme ve şifreli ZIP istekleri modele sorulmadan, nedeni ve menüdeki yolu söylenerek geri çevrilir; asistan parola istemez.
- Aracı olmayan bir istekte model nedenini söyleyip uygulamada nasıl yapılacağını anlatır; uygulamanın menü ve düğme rehberi modele verilir.
- Başarısız işlem kartında "Neden?" düğmesi hatayı açıklatır.

**Zip ve unzip:** Asistan sıkıştırır ve arşiv açar. Klasörün kendisi ya da içindekiler alınabilir; hariç tutulan adlar her derinlikte atlanır ("build olmadan"). Var olan arşivin üzerine yazılmaz.

**Paneller:** "panel 1", "panel 2" ekrandaki panelleri, "bu klasör" açık paneli belirtir.

**Durdur:** Uzun süren bir soru durdurulabilir; cevaplar 1024 belirteçle sınırlı.

**Doğrulanmayan:** Aracı olmayan isteklerde modelin anlattığı adımlar 4B modelin sınırına bağlıdır; bazen var olmayan bir ayrıntı söyleyebilir.

## v1.4.0 (2026-12-17) — Yerel Asistan ve Yeni İkon

**Yerel asistan (isteğe bağlı):** Uygulamanın içinde çalışan bir yapay zekâ asistanı (Qwen3.5 4B, llama.cpp). Yalnızca uygulama açıkken çalışır; internete bir şey göndermez. Model pakete girmez: kullanıcı asistanı açınca, seçtiği klasöre indirilir. İstemeyen için asistan kapalı kalır, uygulama eskisi gibi çalışır.
- Türkçe isteği dosya işlemine çevirir (kopyala, taşı, yeniden adlandır, klasör aç); her işlem onay kartından sonra uygulamanın kendi işlem motoruyla yapılır.
- Başarısız bir işlemin nedenini açıklar.
- Yedekleme ve eşitleme işlerini kaydeder, zamanlar (macOS'ta launchd), çalıştırır ve raporunu gösterir.
- Bağlantı kurmaya yardım eder (SMB, SFTP, FTP, WebDAV, bulut); formu doldurur, parolayı kullanıcı girer. Ağdaki sunucuları tarar.
- Ayarları değiştirir (tema, dil, yazı boyutu, sıralama, gizli dosyalar…).
- Dosya arar (ad, tür, boyut, tarih) ve bir klasörün neyle dolduğunu gösterir.
- Program arar ve kurar (macOS: Homebrew, Windows: winget).
- Mole ile önbellek temizliği yapar ve uygulama kaldırır; her şey çöp kutusuna gider, geri alınabilir.

**Güvenlik:** Parolalar modele gitmez. Asistan hiçbir şeyi kalıcı silmez. Yerel model sunucusunun anahtarı artık komut satırında görünmüyor; uygulama `kill` ile kapatılınca sunucu da kapanıyor.

**Dağıtım:** llama-server macOS (Apple Silicon) paketine ve Windows ZIP'ine ekleniyor; sabit SHA-256 özetiyle doğrulanıyor. Intel Mac'te asistan, bilgisayarda kurulu bir llama-server ile çalışır.

**Yeni ikon:** turkuaz klasör, içinde köknar, köşede asistanın yıldızı. Tüm platformlar için tek kaynaktan çiziliyor (`tool/app_icon/generate_app_icon.dart`).

**Doğrulanmayan:** Windows ve Linux'ta hiç denenmedi. Program kurulumu, Mole temizliği ve uygulama kaldırma gerçek modelle önizleme düzeyinde denendi; gerçek kurulum ve silme yapılmadı. Windows'ta Mole bağlı değil.

## v1.3.2 (2026-12-17) — Büyük Klasör Kopyası

**Hatalar:**
- Sembolik linkler (hedef desteklemiyorsa) ve soket gibi özel dosyalar kopyayı durdurmuyor; atlanıyor ve sonuçta "N öğe atlandı" diye listeleniyor. Taşımada bu öğeler varsa taşıma kopyalamadan önce duruyor.
- Kopya sırasında kaynakta silinen dosya anlaşılır mesajla bildiriliyor.
- WebDAV bağlantısı kopunca dosya 2–5–10 saniye arayla en çok 3 kez yeniden deneniyor; ekranda "Bağlantı koptu, yeniden deneniyor" yazıyor.

**Hız (WebDAV):**
- Her dosyadan sonra hedef klasörün tamamı listelenmiyor; büyük klasörlerde süre katlanarak artmıyor (23 saatlik tahmin sorunu).
- Küçük dosya başına istek sayısı 7'den 4'e indi.
- Yerel diskten WebDAV'a aynı anda 8 dosya gönderiliyor (önce 4).

**Diğer:** `third_party/smb_connect` deposuna eklendi; temiz klondan derleniyor.

**Doğrulanmayan:** yeniden deneme ve istek azaltma sahte sunucuyla test edildi. Gerçek sunucuda kullanıcı kopyası hatasız bitti; hız ölçülmedi.

## v1.3.1 (2026-12-16) — Kopyalama Hataları

**Hatalar:**
- Klasör kopyasında dosyalar, klasörleri oluşmadan gönderilmeye başlıyordu; artık önce klasörler hazırlanıyor. Klasör oluşturulamazsa kopya gerçek nedenle duruyor ("Klasör oluşturulamadı: …").
- WebDAV klasör hataları ham sunucu metni yerine anlaşılır mesajla gösteriliyor (üst klasör yok, yetki yok, sunucu hatası, zaman aşımı, sunucuya ulaşılamadı).
- WebDAV sunucusu klasörü bir anlığına kilitli tutunca (HTTP 423) kopya duruyordu; artık 0,5–1–2–4 saniye arayla yeniden deneniyor. Kilit açılmazsa "sunucu klasörü kilitli tuttu" mesajıyla duruyor.
- Kopyalama sırasında ilerleme panelinin yüksekliği değişip alt kısım titriyordu; panel artık sabit yükseklikte.
- Doğrulama kapalıyken log "verified=true" yazıyordu; artık "verified=not-requested". SMB bağlantısı kapanırken çıkan hata sessizce yutulmuyor, loga yazılıyor.

**Testler:** klasör hazırlama sırası, WebDAV klasör hataları, 423 yeniden denemesi, panel yüksekliği, doğrulama logu ve SMB kapanış hatası. Tam süit geçti.

**Doğrulanmayan:** 423 yeniden denemesi ve klasör hataları yalnızca sahte sunucuyla test edildi, gerçek sunucuyla değil.

## v1.3.0 (2026-12-16) — Arayüz Yenileme

**Sürücü ikonları:**
- Her sürücü ve bağlantının ikonu ve rengi ayrı ayrı değiştirilebiliyor: sürücü çubuğunda veya kenar çubuğunda sağ tık → "İkonu değiştir". Seçim tek yerde saklanıyor; bir yerde değişince her yerde değişiyor.
- Beş ayrı ve birbirini tutmayan ikon tanımı tek kaynakta (`lib/core/icons/item_icons.dart`) birleşti; yenisinin eklenmesini bir test engelliyor.

**Tema:**
- Material 3, Fir'in turkuaz ana rengiyle (açıkta `#00838F`, koyuda `#00E5FF`), Kar (açık) ve Kabuk (koyu) zeminlerle.
- Arşiv işleri Reçine, başarı yeşil, o anki dosya çubuğu mavi. Kabuk, ilerleme paneli, küçük ilerleme kutusu ve sekme çubuğunda sabit renk kalmadı; bir test bunu koruyor. Renklerin zeminle kontrastı test ediliyor.

**Yazı tipleri:**
- Ayarlar → Yazı tipleri: menüler ve dosya listesi için ayrı yazı tipi ve 10–20 punto. Seçici, bilgisayarda yüklü fontları aranabilir listede, her adı kendi yazı tipiyle gösteriyor (macOS: NSFontManager; Windows: PowerShell; Linux: fc-list).
- Varsayılan artık sistem yazı tipi (sabit `'SF Pro'` kaldırıldı). Dosya listesinde rakamlar eşit genişlikte; tarih sütunu bir tarihin sığacağı genişlikten daralmıyor.

**Diğer:**
- Sürüm numarası ana pencerenin sağ alt köşesinde görünüyor.

**Testler:** ikon kaynağı, ikon ve yazı tipi ayarlarının kalıcılığı, ikon ve font seçicileri, tema kontrastı, renk ve ikon koruma testleri. Tam süit geçti.

**Doğrulanmayan:** Windows ve Linux font listesi gerçek makinede denenmedi (yalnızca çıktı ayrıştırma testli). İlerleme panelinin renkleri gerçek bir işlem sırasında gözle kontrol edilmedi.

## v1.1.3 (2026-10-31) — Yavaş Kopya/Hareket Analizi

Bu sürümde, uzak/bulut sunucularında kopya ve hareket işlemlerinin yavaş olmasının nedenleri derinlemesine analiz edilmiştir. Aşağıda özetlenen bulgular, gelecekteki geliştirme ve optimizasyonlar için temel oluşturacaktır:

### Ana Bulgular
- `move()` metodu, sunucu tarafında yeniden adlandırma yerine kopya + doğrulama + silme işlemi gerçekleştirir.
- `local_provider.dart` dosyasında, her ilerleme bildirimi için 1ms yapay gecikme eklenmiştir.
- `panel_controller.dart` dosyasında, izleyici (watcher) için debounce mekanizması yoktur.
- `file_operations_service.dart` ve `file_tree_inventory_service.dart` dosyalarında, hazırlık aşamasında throttle mekanizması eksikdir.
- `webdav_provider.dart` ve `nextcloud_provider.dart` dosyalarında, sunucu tarafı COPY işlemi desteklenmemektedir.
- `ftp_provider.dart` dosyasında, `stat()` metodu, üst klasör listesini tetikler.
- `google_drive_provider.dart` dosyasında, yazma işlemi sırasında tüm dosya bellekte tutulur.
- `parallel_transfer_capable.dart` dosyasında, yalnızca Local ve WebDAV sunucuları paralel transfer destekler.
- `sftp_provider.dart` dosyasında, 269. satırda, offset eksikliği ve beklenmeyen yazıcı (writer) nedeniyle veri bozulma riski bulunmaktadır.

### Önerilen Çözümler
1. Sunucu tarafı yeniden adlandırma (rename) desteklenmiyorsa, `move()` metodu yerine `copy` ve `delete` metotları kullanılmalıdır.
2. `local_provider.dart` dosyasında, 1ms gecikme kaldırılmalıdır.
3. `panel_controller.dart` dosyasında, izleyici için debounce mekanizması eklenmelidir.
4. `file_operations_service.dart` ve `file_tree_inventory_service.dart` dosyalarında, hazırlık aşamasında throttle mekanizması eklenmelidir.
5. `webdav_provider.dart` ve `nextcloud_provider.dart` dosyalarında, sunucu tarafı COPY işlemi desteklenmelidir.
6. `ftp_provider.dart` dosyasında, `stat()` metodu optimize edilmelidir.
7. `google_drive_provider.dart` dosyasında, yazma işlemi bellek kullanımını azaltacak şekilde optimize edilmelidir.
8. `parallel_transfer_capable.dart` dosyasında, paralel transfer desteklenmeyen sunucular için destek eklenmelidir.
9. `sftp_provider.dart` dosyasında, 269. satırda bulunan offset eksikliği ve beklenmeyen yazıcı nedeniyle veri bozulma riski giderilmelidir.

Bu analiz sonucunda, geliştirme süreci daha verimli ve hedefe yönelik hale gelmiştir. Gelecek oturumlarda bu bulgulara dayanarak ilerlenecektir.

## v1.1.1 (2026-10-24) — Transfer Performansı Seansı

**Hatalar (P0):**
- Google Drive / OneDrive / Dropbox listeleme ve aramalarında sayfalama eksikti; büyük klasörlerde dosyalar sessizce listelenmiyordu (`collectAllPages` ile tam sayfa toplama).
- WebDAV `stat()` her hatayı "bulunamadı" sayıyordu; ağ kopması/timeout/izin hatası artık doğru sınıflandırılıyor.
- Bulut adaptörlerinden ham API hataları UI'a sızıyordu; hepsi standart `StorageException`'a sarıldı (parola/token asla mesaja girmez).
- Google Drive 5 MB üzeri tek-istek yüklemeleri hata veriyordu; resumable upload'a geçildi.
- Dizin kopyasında manifest araması dosya başına tam tarama yapıyordu (O(n²)); tek seferlik indeks haritasına çevrildi.

**Performans:**
- Hazırlık/tarama: alt dizinler parent listesinden gelen metadata ile geziliyor; dizin başına uzak istek 2'den 1'e indi (WebDAV'da 2×PROPFIND → 1×PROPFIND).
- Kopya hızı: dosya-başı paralel kopya (`ParallelTransferCapable`; Local ve WebDAV 4'er eşzamanlı yaprak). Durumlu protokoller (FTP/SMB/SFTP), tam-buffer bulutlar ve multipart sarmalayıcı güvenlik gereği serial kaldı. %100 sonrası bekleme ve rollback güvenliği için terminal hata yalnızca tüm aktif kopyalar bitince yayılır.
- %100 sonrası doğrulama: uzak hedefler artık dosya başına değil, dizin başına tek listeyle doğrulanıyor (N PROPFIND → D PROPFIND).

**Klavye:**
- TC tarzı klasör boyutu: klasör seçiliyken **Boşluk** artık boyutu hesaplayıp boyut sütununda gösteriyor (dosyalarda Boşluk eskisi gibi QuickLook). Hesaplama canlı sayarak ilerler (0,4 sn'de bir güncelleme); okunamayan öğeler sonucu artık geçersiz kılmaz — okunabilen kısım gösterilir, eksik olabilecek kısım bilgi çubuğuyla dürüstçe bildirilir. Klasör değişince/panel kapanınca yarım tarama iptal edilir. Daha önce altyapısı var ama tetiksiz kalan "boyut hesapla" akışı (envanter taraması tabanlı, symlink takip etmez) böylece erişilebilir oldu.

**Testler:** `test/core/storage/providers/cloud/` (sayfalama + hata eşleme), `test/core/storage/file_tree_inventory_service_test.dart` (stat regresyon kilidi), `test/core/storage/webdav_inventory_test.dart`, `test/features/file_operations/parallel_leaf_copy_test.dart` (fan-out + drain + serial fallback), `test/core/storage/file_tree_verification_service_test.dart` (batch doğrulama). Tam süit: 445 geçti.

**Doğrulanmayan:** Gerçek WebDAV/bulut sunucusuna karşı ölçüm yapılmadı (Docker fixture bekliyor) — kazançlar fake/mock ortamda doğrulanmıştır.

**Erteleme kararları:** PROPFIND depth=infinity (paket fork'u gerektirir), tam boru-hattı tarama-kopya, multipart parça paralelliği, uçtan uca streaming ve geçici-hata retry'ı (TransferProgress hata-kodu sözleşmesi değişimi gerektirir) — her biri ayrı görev olarak planlandı.

## v1.1.0 (önceki taban)

- `pubspec.yaml`'da var olan sürüm tabanı; bu dosya o sürümden itibaren tutulmaktadır.
