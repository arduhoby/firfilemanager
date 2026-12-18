# Fir File Manager İlerleme Planı

Başlangıç tarihi: 30 Ağustos 2026  
Son doğrulama: 31 Ağustos 2026

Hedef platformlar:

- macOS 26.6.6, Apple Silicon
- Windows AMD64

Ana öncelik: Kopyalama, taşıma, arşivleme ve senkronizasyon işlemleri hiçbir dosyayı sessizce atlamamalı; işlem yalnız bağımsız hedef kontrolü ve SHA-256 doğrulaması tamamlandığında başarılı sayılmalıdır.

## 1. Tek dosya ağacı envanteri

`FileTreeInventoryService` bütün dosya ağacı taramalarının tek sahibi olacaktır. Aşağıdaki giriş noktaları aynı servisi kullanacaktır:

- Kopyalama
- Taşıma
- ZIP, TAR ve TAR.GZ oluşturma
- Manuel ve zamanlanmış senkronizasyon
- Klasör özellikleri
- Panel komut satırından başlatılan dosya işlemleri

Uygulama durumu — **TAMAMLANDI, 30 Ağustos 2026**:

- Yerel macOS/Windows ve uzak/depolama sağlayıcıları için kanonik `FileTreeInventoryService` ile manifest modelleri eklendi.
- Gizli öğeler panel görünürlük ayarından bağımsız olarak envantere giriyor.
- Yerel dosya başına kaynak SHA-256 değeri, işlem sırasında değişim kontrolü, okunamayan öğe raporu, sınır ve bağlantı döngüsü koruması eklendi. Mevcut uzak sağlayıcı okuma sözleşmesi ham veri akışı vermediği için uzak SHA-256 değeri 2. bölümde sağlayıcı sözleşmesi genişletilene kadar bilinçli olarak boş bırakılıyor; sahte bir doğrulama değeri üretilmiyor.
- Kopyalama ve taşıma planı ile klasör aktarımı aynı envanter manifestini kullanıyor; klasörler ve gizli dosyalar manifestten tek tek işleniyor.
- ZIP, TAR ve TAR.GZ oluşturma aynı envanter manifestini kullanıyor; arşiv motorundaki bağımsız özyinelemeli tarayıcı kaldırıldı.
- Manuel ve zamanlanmış senkronizasyon aynı envanteri kullanıyor; önceki bağımsız senkron tarayıcısı kaldırıldı.
- Klasör özellikleri aynı envanteri kullanarak dosya, klasör, bağlantı ve toplam mantıksal boyut bilgilerini gösteriyor.
- Sembolik bağlantılar ve desteklenmeyen uzak arşiv kaynakları sessizce atlanmıyor; işlem açık hata/erişilemiyor sonucuyla duruyor.
- Eksik ya da erişilemeyen taşıma kaynağında ön denetim başarısız olur; çapraz sağlayıcı taşımada kopya tamamlanmadan kaynak silinmez ve pano korunur. Yerel sağlayıcı çocuk öğe okunamadığında öğeyi sessizce atlamak yerine envanteri eksik sayar.
- Boş klasörler ve gizli boş klasörler ZIP, TAR ve TAR.GZ manifestine açık klasör girdisi olarak eklenir.
- Daha önce atlanan 4.292 gizli dosyayı temsil eden kalıcı regresyon fixture/testi eklendi ve geçti.
- Tam test takımı 30 Ağustos 2026 tarihinde çalıştırıldı. Kapsam: gizli dosyalar, başarısız kök/çocuk erişimi, tek dosya ve klasör taşıma ön denetimi, pano taşıması, manuel/zamanlanmış senkron ön denetimi ile ZIP/TAR/TAR.GZ boş klasör regresyonları.
- Panel komut satırı henüz uygulamada bulunmadığı için bağlanacak ikinci bir tarayıcı yoktur. 7. bölümde eklendiğinde dosya işlemleri doğrudan bu ortak servis/süreçlere yönlendirilecektir.
- 1. bölüm yalnızca kaynak envanteri ve bütün giriş noktalarının ortaklaştırılmasını tamamlar. Hedefin bağımsız SHA-256 doğrulaması ve yalnız doğrulama sonrası `OK` sonucu 2. bölümün işidir; henüz tamamlandı sayılmamıştır.

Her envanter öğesi şu bilgileri taşıyacaktır:

- Normalize edilmiş göreli yol
- Dosya, klasör veya sembolik bağlantı türü
- Mantıksal dosya boyutu
- Değiştirilme zamanı
- Gizli dosya durumu
- Sembolik bağlantı hedefi ve gerçek hedef kimliği
- SHA-256 özeti
- Okunamadı, atlandı veya işlem sırasında değişti durumu

Dosya sayımı yalnızca ilerleme göstergesi olmayacaktır. Başarı için planlanan yollar, işlenen yollar ve hedefte bağımsız olarak doğrulanan yollar aynı olmalıdır. Aynı sayıda fakat farklı dosyalardan oluşan hedef `OK` alamaz.

## 2. Zorunlu SHA-256 doğrulaması

Uygulama durumu — **TAMAMLANDI, 30 Ağustos 2026**:

- `FileTreeVerificationService`, kaynak hash'ini işlem öncesinde alır; hedefi yeniden okuyarak yol, tür, boyut ve SHA-256 değerini doğrular.
- Kopya, aynı sağlayıcı taşıma, farklı sağlayıcı taşıma öncesi kopya, manuel senkron ve zamanlanmış senkron yalnız doğrulama sonrası başarılı olur. Taşıma kaynağı bu koşul sağlanmadan silinmez.
- ZIP, TAR ve TAR.GZ, atomik olarak hedefe geçirilmeden önce manifestteki her dosyanın yolunu, boyutunu ve açılmış içeriğinin SHA-256 değerini doğrular. Çoklu hedefe arşiv kopyası da aynı doğrulamadan geçer.
- Ham içerik sözleşmesi olmayan uzak sağlayıcılar doğrulama sırasında tek dosyayı güvenli geçici yerel alana alır ve gerçek içerik hash'i hesaplanır. Desteklenmeyen sağlayıcı sahte `OK` üretemez.

SHA-256 her dosya için zorunlu olacaktır.

- Kaynak envanteri oluşturulurken kaynak SHA-256 değeri hesaplanır.
- İşlem tamamlandıktan sonra hedef dosya yeniden okunur ve SHA-256 değeri hesaplanır.
- Dosya yolu, türü, boyutu ve SHA-256 değerinin tamamı eşleşmeden dosya doğrulanmış sayılmaz.
- Hash alınamayan dosya `doğrulanamadı` olarak raporlanır; işlem başarılı gösterilmez.
- Kaynak hash alındıktan sonra değişirse işlem `kaynak işlem sırasında değişti` sonucuyla başarısız olur.
- Büyük dosyalarda hash ilerlemesi byte bazında gösterilir ve iptal edilebilir olur.
- Aynı kaynak envanteri çok hedefli işlemlerde yeniden kullanılır; her hedefin hash doğrulaması ayrı yapılır.

Başarı durumları:

- `Doğrulandı — OK`
- `Eksik dosyalar var`
- `Fazladan dosyalar var`
- `Tür veya boyut uyuşmazlığı`
- `SHA-256 uyuşmazlığı`
- `Erişilemeyen dosyalar var`
- `Kaynak işlem sırasında değişti`
- `İşlem iptal edildi`
- `Doğrulama başarısız`

Başarı sesi yalnızca `Doğrulandı — OK` sonucunda çalacaktır.

## 3. İşlem türlerine göre doğrulama

Uygulama durumu — **KOD TAMAMLANDI, 30 Ağustos 2026**:

- Kopyalama ve aynı sağlayıcı taşıma, işlemden sonra hedef kökü yeniden tarar. Beklenen yolların tamamı ile tür ve boyutları karşılaştırılır; eksik, fazladan veya farklı türdeki tek yol işlemi başarısız yapar. Dosyaların SHA-256 doğrulaması bu bağımsız taramadan sonra da zorunludur.
- Klasör ağacında yalnız dosya sayısı eşitliği başarı sayılmaz. Boş klasörler ile gizli dosya ve klasörler de hedef ağaç eşleştirmesine dahildir.
- Kopya, taşıma, arşiv ve senkron son durumları artık yapılandırılmış doğrulama sonucu taşır. Arayüz `Doğrulandı — OK` ile doğrulanan/toplam dosya sayısını gösterir; başarı sesi yalnız bu sonuçta çalar.
- Çok hedefli kopya/taşıma ve senkron, her hedefin tamamlanmış doğrulamasını ayrı zorunlu koşul kabul eder. Zamanlanmış senkron zaten aynı `executeSync` yolunu çalıştırdığından hash veya eksik yol hatası geçmiş raporundaki `failures` alanına yazılır.
- ZIP, TAR ve TAR.GZ, zaten manifestin tüm yollarını tekrar okuyup fazladan/eksik yol, tür/boyut ve açılmış içerik SHA-256 değerini kontrol ettikten sonra atomik olarak yayımlanmaktadır; bu sonuç da doğrulanmış arşiv başarısı olarak iletilir.
- Kullanıcının isteği uyarınca bu bölüm için uygulama derlemesi veya test derlemesi çalıştırılmadı. Biçim ve değişiklik tutarlılığı derleme yapmadan denetlendi; planın tüm maddeleri bittikten sonra iki platformda kabul testi çalıştırılacak.

### Kopyalama

Kaynak envanteri işlem öncesinde hazırlanır. Kopyalamadan sonra hedef yeniden taranır ve yollar, türler, boyutlar ve SHA-256 değerleri karşılaştırılır.

### Taşıma

Hedef tamamen doğrulanmadan kaynak silinmez. Çok hedefli taşımalarda bütün hedefler bağımsız olarak doğrulanmadan kaynak temizlenmez. Aynı disk üzerindeki hızlı yeniden adlandırma/taşıma işleminde de hedef varlığı ve kaynak yokluğu doğrulanır.

### ZIP, TAR ve TAR.GZ

Arşiv oluşturulduktan sonra arşiv içindekiler yeniden okunur. Manifestteki her yolun arşivde bulunduğu, boyutunun ve açılan içeriğinin SHA-256 değerinin kaynakla eşleştiği doğrulanır. Sadece dosya başlığının geçerli veya arşivin boş olmaması başarı için yeterli değildir. Doğrulanmış arşiv hazır olmadan mevcut hedef arşivin üzerine yazılmaz.

### Senkronizasyon

Onaylanmış senkron seçimindeki her dosya hedefte bağımsız doğrulanır. Çoklu hedeflerin her biri ayrı sonuç üretir. Zamanlanmış işler de aynı doğrulama prosedürünü kullanır ve eksik yol/hash uyuşmazlıklarını geçmiş raporuna kaydeder.

## 4. Sembolik bağlantı ve junction politikası

Uygulama durumu — **KOD TAMAMLANDI, 30 Ağustos 2026**:

- Ortak `FileTreeInventoryService`, yerel sağlayıcıdaki çözülebilen dosya ve klasör bağlantılarını hedef içerik olarak, bağlantının ekranda görünen göreli yolu altında manifest'e ekler. Böylece kopya, taşıma, arşiv ve senkron aynı içeriği kullanır; bağlantı girdisi sessizce atlanmaz.
- Çözümlenmiş fiziksel klasör kimliği ziyaret kümesinde tutulur. Döngü, kırık bağlantı, derinlik veya sınır aşımı eksik envanter üretir ve dosya işlemi başarıyla devam etmez.
- Seçili kökün dışına çözümlenen hedefler `externalLinkTargetCount` ile envanterde görünür; görünür bağlantı yolu korunur. Klasör bağlantısı için çözülmüş hedef kimliği ile bağlantı hedefi manifestte tutulur.
- Uzak sağlayıcı bir bağlantıyı güvenle çözmek için gerekli sözleşmeyi sunmuyorsa bağlantı `okunamadı` olarak raporlanır; sahte ya da eksik başarı sonucu üretilmez.
- Windows junction davranışı, yerel sağlayıcının bağlantı olarak bildirdiği öğelerle aynı ortak yol üzerinden ele alınır. Gerçek Windows/macOS kabul deneyi, planın sonundaki platform testleri sırasında yapılacaktır; kullanıcı talimatı gereği bu bölümde uygulama/test derlemesi çalıştırılmadı.

Varsayılan davranış, sembolik bağlantının hedef içeriğini bağlantının görünen yolu altında işleme dahil etmektir. Hiçbir bağlantı sessizce atlanmaz.

Güvenlik önlemleri:

- Gerçek hedef kimliği ile döngü algılama
- Ziyaret edilen hedef kümesi
- Azami derinlik ve öğe sınırı
- Kırık bağlantının açık hata olarak raporlanması
- Seçilen kökün dışına çıkan hedeflerin raporda belirtilmesi
- Erişilemeyen hedeflerde başarılı sonuç verilmemesi

Hedef sağlayıcı bağlantıyı bağlantı olarak koruyabiliyorsa ileride `bağlantıyı koru` seçeneği eklenebilir. Varsayılan tam ve kendi kendine yeterli kopya/arşiv davranışı olacaktır.

## 5. İzin hataları ve yönetici yetkisi

Uygulama durumu — **KOD VE WINDOWS DOĞRULAMASI TAMAMLANDI, 31 Ağustos 2026**:

- `PermissionRecoveryPolicy`, yerel erişim reddini uzak bağlantı/hesap izni hatasından ayıran tek sınıflandırma noktasıdır. Yerel hata için yalnız sabit işlem türü ve seçilmiş yolları taşıyan `PermissionRecoveryRequest` tanımlıdır; parola, token veya ham komut taşımaz.
- Yerel sağlayıcı bu ortak politika için işaretlendi; uzak FTP, SFTP, WebDAV, SMB ve bulut sağlayıcıları hiçbir zaman yerel UAC/root seçeneği alamaz.
- Kullanıcıya erişilemeyen yol listesi ile `Yönetici yetkisiyle yeniden dene` eylemi gösterilir. Windows aynı imzalanabilir uygulama yürütücüsünün yalnız sabit `copy/delete/mkdir` işlemlerini kabul eden UAC kipini, macOS ise sistem yönetici kimlik doğrulamasını kullanır; uygulama parola görmez.
- Yetkili taşıma daima `kopyala → hedef ağaç/SHA-256 doğrula → kaynağı sil → kaynak yokluğunu doğrula` sırasındadır. Doğrulanmamış hedefte kaynak silinmez. Seçili kökün dışına çıkan bağlantılar yetkili işlemde reddedilir ve hedefin doğrudan seçilmesi istenir.
- Dart regresyon testleri ve Windows x64 yerel kod derlemesi geçti. macOS Swift/Xcode derlemesi bu Windows çalışma ortamında çalıştırılamadığından Apple Silicon kabulü gerçek Mac üzerinde aşağıdaki son komutla ayrıca yapılacaktır.

İzin hataları eksik dosya veya normal atlama olarak gizlenmez.

1. Ön tarama erişilemeyen yolları ve işletim sistemi hata kodlarını belirler.
2. Kullanıcıya erişilemeyen dosya/klasör listesi gösterilir.
3. `Yönetici yetkisiyle yeniden dene` seçeneği sunulur.
4. macOS, işletim sisteminin yönetici kimlik doğrulama penceresini açar.
5. Windows, UAC yükseltme penceresini açar.
6. Yükseltilmiş yardımcı yalnız seçilen, türü belirlenmiş dosya işlemini gerçekleştirir.
7. İşlemden sonra envanter ve SHA-256 doğrulaması baştan yapılır.

Uygulama admin/root parolasını kendi alanında istemez, görmez veya saklamaz. Bütün uygulama yönetici olarak çalıştırılmaz. Uzak FTP, SFTP, WebDAV, SMB veya bulut bağlantılarındaki izin sorunlarında yerel yönetici yetkisi istenmez; bağlantı kimlik bilgileri ve uzak sunucu izinleri raporlanır.

## 6. Gelişmiş klasör özellikleri

Uygulama durumu — **KOD VE TEST TAMAMLANDI, 31 Ağustos 2026**:

- Sağ tık penceresi doğrudan ortak `FileTreeInventoryService` sonucunu kullanır; panel görünürlüğünden bağımsız olarak gizli öğeler dahildir.
- Dosya, klasör, bağlantı, mantıksal boyut, fiziksel disk kullanımı, okunamayan öğe, değişiklik/erişim tarihleri ve izinler gösterilir. Windows fiziksel alanı yerel API, macOS tahsis edilmiş dosya boyutu anahtarlarıyla hesaplar; uzak sağlayıcıda `Bilinmiyor` gösterilir.
- Tarama iptal edilebilir. Klasör rengi korunur ve macOS yerel klasöründe ortak `NativeFileInfoService` üzerinden gerçek Finder `Bilgi Ver` penceresi açılır.

Klasör sağ tık `Özellikler` penceresi aynı `FileTreeInventoryService` envanterini kullanacaktır.

Gösterilecek bilgiler:

- Dosya sayısı
- Klasör sayısı
- Sembolik bağlantı sayısı
- Toplam mantıksal boyut
- Yerel dosyalarda diskte kapladığı alan
- Okunamayan veya doğrulanamayan öğe sayısı
- Değiştirilme tarihi
- İzinler
- Klasör rengi

Tarama ilerlemeli ve iptal edilebilir olacaktır. Gizli dosyalar sayıma dahildir. Uzak sağlayıcı fiziksel disk kullanımını bildirmiyorsa `Diskte kapladığı alan: Bilinmiyor` gösterilir.

macOS yerel klasörlerinde özel özellikler penceresinde `Finder’da Bilgi Ver` düğmesi bulunacaktır. Mevcut Finder bilgi servisi yeniden kullanılacak, klasör rengi özelliği korunacaktır.

## 7. Her panelin altında komut satırı

Uygulama durumu — **KOD VE TEST TAMAMLANDI, 31 Ağustos 2026**:

- Her panelin altında bağımsız `PanelCommandBar(panelId)` yer alır; geçmiş, çıktı, çalışan komut, iptal belirteci ve çıkış kodu panel ailesinde ayrı tutulur.
- Sağlayıcı çözümü `panelStorageProviderProvider` altında tekleştirildi. `copy`, güvenli `move`, `delete`, `zip` ve `sync` aynı doğrulamalı servisleri kullanır; yalnız ilgili panel yenilenir.
- Ham PowerShell/zsh yalnız yerel sağlayıcıda ve ilk kullanım güvenlik uyarısından sonra panel çalışma klasöründe çalışır. Uzak sağlayıcı reddedilir. Bir panelin iptali diğer panelin belirtecini etkilemez.

Her `FilePanel`, kendi `PanelCommandBar(panelId)` bileşenine sahip olacaktır.

Her panel için bağımsız olarak tutulacak durumlar:

- Çalışma klasörü ve sağlayıcı
- Komut geçmişi
- Standart çıktı ve hata çıktısı
- Çalışan komut
- İptal durumu
- Son çıkış kodu

Ortak Fir komutları:

- `cd`
- `ls` / `dir`
- `mkdir`
- `rm` / `del`
- `cp` / `copy`
- `mv` / `move`
- `zip`
- `sync`
- `clear` / `cls`

`cd` yalnız komutun yazıldığı panelin yolunu değiştirir. Dosya işlemi yapan komutlar işletim sistemine doğrudan verilmez; uygulamanın doğrulamalı dosya işlem servisini kullanır. Böylece komut satırından başlatılan kopyalama, taşıma, ZIP ve senkronizasyon da SHA-256 doğrulamasından geçer.

Yerel panellerde `!komut` ile PowerShell veya macOS `zsh` ham komutu çalıştırılabilir. İlk kullanımda güvenlik uyarısı gösterilir. Uzak sağlayıcılarda ham işletim sistemi komutları kapalıdır; ortak Fir komutları sağlayıcı sözleşmesi üzerinden çalışır. Silme işlemleri onay ister. Komut tamamlandığında yalnız ilgili panel yenilenir. Farklı paneller aynı anda bağımsız komut çalıştırabilir.

## 8. Uygulama sırası

1. Gerçek 4.292 eksik dosyalı vaka için kalıcı regresyon fixture/testi.
2. `FileTreeInventoryService`, manifest modeli, SHA-256 ve sembolik bağlantı politikası.
3. Kopyalama doğrulaması.
4. Taşıma doğrulaması ve doğrulanmadan silmeme kuralı.
5. ZIP, TAR ve TAR.GZ içerik/SHA-256 doğrulaması.
6. Manuel, çok hedefli ve zamanlanmış senkronizasyon doğrulaması.
7. İzin raporu ve macOS/Windows yönetici yetkisi yardımcısı.
8. Gelişmiş klasör özellikleri ve Finder `Bilgi Ver` düğmesi.
9. Panel başına komut satırı ve platform yürütücüleri.
10. Windows AMD64 ve macOS Apple Silicon kabul testleri.

31 Ağustos 2026 sonuçları:

- 1–9 tamamlandı; tüm Flutter paketi **195/195 geçti**.
- Hedefli statik denetimde hata bulunmadı. Projenin tümünde daha önceden bulunan lint/uyarı borcu nedeniyle genel `flutter analyze` sıfır koduyla kapanmıyor; bu durum yeni dosya işlemi testlerinin veya release derlemesinin başarısızlığı değildir.
- Windows AMD64 release son kaynaklarla yeniden üretildi ve PE makine değeri `0x8664` doğrulandı. EXE güncel `app.so` ile yedi saniyelik açılış testinde çalışır kaldı.
- Windows release: `build/windows/x64/runner/Release/fir_file_manager.exe`.
- Windows EXE SHA-256: `470531247AABE9B2F479741FA86242B37136704AD67C7C22A359327E6881C762`.
- Windows `app.so` SHA-256: `FD7EE6DB3B08607D3D53AC464A1D28D3CAF70EC35DB176FD8D15B72E3AD829E0`.
- macOS Apple Silicon kaynak/ayar denetimi tamamlandı; yükseltilmiş dosya işlemleri ana iş parçacığını kilitlemeden çalışacak ve yalnız sabit `copy/delete/mkdir` sözleşmesini kabul edecek şekilde yazıldı. Bu Windows makinede Xcode/Swift derleyicisi bulunmadığı için gerçek macOS derleme ve açılış testi burada kanıtlanamaz. Mac üzerinde son kabul: `flutter test && flutter build macos --release`, ardından `file build/macos/Build/Products/Release/fir_file_manager.app/Contents/MacOS/fir_file_manager` çıktısında `arm64` doğrulanacaktır.

## 10. Son güvenlik ve veri bütünlüğü kabulü

Uygulama durumu — **WINDOWS KABULÜ TAMAMLANDI, macOS FİZİKSEL KABULÜ BEKLİYOR, 31 Ağustos 2026**:

- Kaynağın kendisine veya kendi alt klasörüne kopyalama/taşıma engellenir.
- Mevcut hedefin üzerine yazma geçici kardeş dosya ve geri alma yedeğiyle atomik yapılır; iptal veya hata eski hedefi korur.
- Çoklu taşıma sırasında kısmi izin hatasında bütün kaynaklar ve kesin hedef yolları yönetici yeniden deneme isteğinde korunur.
- Yönetici yetkili taşıma tek adım `move` kullanmaz; `copy → bağımsız ağaç/SHA-256 doğrulaması → delete` sırasını zorunlu kılar.
- Windows reparse noktaları ile macOS sembolik bağlantıları yetkili yardımcıda reddedilir; derinlik ve toplam öğe sınırları uygulanır.
- ZIP/TAR/TAR.GZ çıkarma işletim sistemi kabuk komutlarına verilmez; yol kaçışı ve bağlantı girdileri reddedilir, sonuç geçici alanda doğrulanıp atomik yayımlanır.
- Panel ham komut iptali Windows'ta süreç ağacını, macOS'ta alt süreçleri sonlandırır; iptal sonucu çıkış kodu `130` olarak raporlanır.
- Ayrı disk güvenli çıkarma kuralı test edilmiştir: Windows sistem diski ve normal klasörler çıkarılamaz, ana disk dışındaki sürücüler için ortak `VolumeService` güvenli çıkarma eylemini sağlar.
- Kullanıcıya ait `portableapps` silme değişikliklerine dokunulmamıştır.

### WebDAV aktarım kontrolü — 31 Ağustos 2026

- WebDAV istemcisine sonlu bağlantı (30 saniye) ve büyük dosyaları destekleyen sonlu aktarım (10 dakika) zaman aşımı eklendi; sonsuz ağ beklemesi kabul edilmez.
- WebDAV kopyalama/okuma sırasında klasör listeleme ve hedef doğrulama istekleri ortak iptal belirtecine bağlandı. Kullanıcı İptal'e bastığında devam eden Dio isteği de iptal edilir ve işlem `cancelled` sonucu üretir.

## 9. Zorunlu test matrisi

- Nokta ile başlayan gizli dosyalar ve `.git`
- Windows Hidden özniteliği
- Unicode ve boşluk içeren yollar
- Sıfır bayt dosyalar ve boş klasörler
- Dosya, klasör, junction ve sembolik bağlantılar
- Kırık bağlantılar, bağlantı döngüleri ve kök dışı hedefler
- İzin engelleri ve yükseltilmiş yeniden deneme
- İşlem sırasında değişen kaynaklar
- Üzerine yazma, yeniden adlandırma ve atlama
- İptal ve disk dolması
- ZIP, TAR ve TAR.GZ
- Çok hedefli kopyalama, taşıma ve senkronizasyon
- SHA-256 uyuşması ve kasıtlı bozuk hedef
- Panel bazında `cd`
- Eşzamanlı panel komutları
- Silme sonrası panel yenileme
- Windows PowerShell ve macOS zsh kaçış/Unicode davranışı
- Uzak panelde ham komutların engellenmesi

## Tamamlanma ölçütü

Bir işlem ancak kaynak ve hedefteki bütün beklenen göreli yollar, türler, boyutlar ve SHA-256 değerleri eşleştiğinde `Doğrulandı — OK` kabul edilir. Atlanan, okunamayan, eksik veya hash değeri uyuşmayan tek bir öğe varsa başarılı sonuç gösterilmez.
