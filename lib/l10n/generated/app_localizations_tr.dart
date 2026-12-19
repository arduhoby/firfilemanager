// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Turkish (`tr`).
class AppLocalizationsTr extends AppLocalizations {
  AppLocalizationsTr([String locale = 'tr']) : super(locale);

  @override
  String get appTitle => 'Fir Dosya Yöneticisi';

  @override
  String get navLocal => 'Yerel';

  @override
  String get navConnections => 'Bağlantılar';

  @override
  String get navServer => 'Sunucu';

  @override
  String get navSettings => 'Ayarlar';

  @override
  String get categoryImages => 'Görüntüler';

  @override
  String get categoryDocuments => 'Belgeler';

  @override
  String get categoryAudio => 'Ses';

  @override
  String get categoryVideo => 'Video';

  @override
  String get categoryDownloads => 'İndirilenler';

  @override
  String get categoryMainStorage => 'Ana Bellek';

  @override
  String get actionCopy => 'Kopyala';

  @override
  String get actionMove => 'Taşı';

  @override
  String get actionDelete => 'Sil';

  @override
  String get actionRename => 'Yeniden Adlandır';

  @override
  String get actionNewFolder => 'Yeni Klasör';

  @override
  String get actionPaste => 'Yapıştır';

  @override
  String get actionSelectAll => 'Tümünü Seç';

  @override
  String get actionRefresh => 'Yenile';

  @override
  String get actionOpen => 'Aç';

  @override
  String get actionOpenDefault => 'Varsayılan Uygulamayla Aç';

  @override
  String get actionOpenWith => 'Şununla Aç';

  @override
  String get actionChooseApplication => 'Uygulama Seç…';

  @override
  String get actionProperties => 'Özellikler';

  @override
  String get actionRevealInFinder => 'Finder\'da Göster';

  @override
  String get actionCompress => 'Sıkıştır';

  @override
  String get actionCompressZip => 'ZIP olarak sıkıştır';

  @override
  String get actionCompressTar => 'TAR olarak sıkıştır';

  @override
  String get actionCompressTarGz => 'TAR.GZ olarak sıkıştır';

  @override
  String get actionExtract => 'Buraya Çıkar';

  @override
  String get actionExtractTo => 'Çıkar…';

  @override
  String get actionClose => 'Kapat';

  @override
  String get actionCancel => 'İptal';

  @override
  String get actionRetry => 'Tekrar Dene';

  @override
  String get actionSave => 'Kaydet';

  @override
  String get actionConnect => 'Bağlan';

  @override
  String get actionDisconnect => 'Bağlantıyı Kes';

  @override
  String get actionAdd => 'Ekle';

  @override
  String get actionEdit => 'Düzenle';

  @override
  String get actionRemove => 'Kaldır';

  @override
  String get sortByName => 'İsim';

  @override
  String get sortByDate => 'Değiştirilme Tarihi';

  @override
  String get sortBySize => 'Boyut';

  @override
  String get sortByType => 'Tür';

  @override
  String get sortAscending => 'Artan';

  @override
  String get sortDescending => 'Azalan';

  @override
  String get panelLeft => 'Sol Panel';

  @override
  String get panelRight => 'Sağ Panel';

  @override
  String get panelActive => 'Aktif Panel';

  @override
  String operationCopying(int count) {
    return '$count öğe kopyalanıyor…';
  }

  @override
  String operationMoving(int count) {
    return '$count öğe taşınıyor…';
  }

  @override
  String operationDeleting(int count) {
    return '$count öğe siliniyor…';
  }

  @override
  String get operationComplete => 'İşlem tamamlandı';

  @override
  String operationFailed(String error) {
    return 'İşlem başarısız: $error';
  }

  @override
  String operationProgress(int current, int total) {
    return '$current / $total';
  }

  @override
  String get connectionTypeSftp => 'SFTP';

  @override
  String get connectionTypeFtp => 'FTP';

  @override
  String get connectionTypeWebdav => 'WebDAV';

  @override
  String get connectionTypeSmb => 'SMB';

  @override
  String get connectionTypeGdrive => 'Google Drive';

  @override
  String get connectionTypeDropbox => 'Dropbox';

  @override
  String get connectionHost => 'Sunucu';

  @override
  String get connectionPort => 'Port';

  @override
  String get connectionUsername => 'Kullanıcı Adı';

  @override
  String get connectionPassword => 'Şifre';

  @override
  String get connectionName => 'Bağlantı Adı';

  @override
  String get connectionAuthMethod => 'Kimlik Doğrulama Yöntemi';

  @override
  String get connectionAuthPassword => 'Şifre';

  @override
  String get connectionAuthKey => 'Özel Anahtar';

  @override
  String get connectionAddNew => 'Yeni Bağlantı Ekle';

  @override
  String get connectionEdit => 'Bağlantıyı Düzenle';

  @override
  String get connectionTest => 'Bağlantıyı Test Et';

  @override
  String get connectionTestSuccess => 'Bağlantı başarılı';

  @override
  String connectionTestFailed(String error) {
    return 'Bağlantı başarısız: $error';
  }

  @override
  String get connectionDisconnected => 'Bağlantı kesildi';

  @override
  String get connectionReconnecting => 'Yeniden bağlanılıyor…';

  @override
  String get serverStart => 'Sunucuyu Başlat';

  @override
  String get serverStop => 'Sunucuyu Durdur';

  @override
  String get serverRunning => 'Sunucu çalışıyor';

  @override
  String get serverStopped => 'Sunucu durduruldu';

  @override
  String get serverSharedFolder => 'Paylaşılan Klasör';

  @override
  String get serverPort => 'Port';

  @override
  String get serverUsername => 'Kullanıcı Adı';

  @override
  String get serverPassword => 'Şifre';

  @override
  String get serverActiveConnections => 'Aktif Bağlantılar';

  @override
  String get serverNoConnections => 'Aktif bağlantı yok';

  @override
  String get serverFtp => 'FTP Sunucusu';

  @override
  String get serverWebdav => 'WebDAV Sunucusu';

  @override
  String get settingsLanguage => 'Dil';

  @override
  String get settingsTheme => 'Tema';

  @override
  String get settingsThemeLight => 'Açık';

  @override
  String get settingsThemeDark => 'Koyu';

  @override
  String get settingsThemeSystem => 'Sistem';

  @override
  String get errorAccessDenied => 'Erişim reddedildi';

  @override
  String errorNotFound(String path) {
    return 'Bulunamadı: $path';
  }

  @override
  String errorAlreadyExists(String path) {
    return 'Zaten mevcut: $path';
  }

  @override
  String errorNetwork(String error) {
    return 'Ağ hatası: $error';
  }

  @override
  String get errorTimeout => 'İşlem zaman aşımına uğradı';

  @override
  String get errorUnknown => 'Bilinmeyen bir hata oluştu';

  @override
  String get confirmDeleteTitle => 'Sil';

  @override
  String confirmDeleteMessage(int count) {
    return '$count öğeyi silmek istediğinize emin misiniz?';
  }

  @override
  String get confirmOverwriteTitle => 'Üzerine Yaz';

  @override
  String confirmOverwriteMessage(String name) {
    return '$name zaten mevcut. Üzerine yazılsın mı?';
  }

  @override
  String get propertiesName => 'İsim';

  @override
  String get propertiesPath => 'Yol';

  @override
  String get propertiesSize => 'Boyut';

  @override
  String get propertiesType => 'Tür';

  @override
  String get propertiesModified => 'Değiştirilme Tarihi';

  @override
  String get propertiesPermissions => 'İzinler';

  @override
  String get propertiesFolder => 'Klasör';

  @override
  String get propertiesFile => 'Dosya';

  @override
  String itemsSelected(int count) {
    return '$count seçili';
  }

  @override
  String itemsCount(int count) {
    return '$count öğe';
  }

  @override
  String get emptyFolder => 'Bu klasör boş';

  @override
  String get progressCurrentFile => 'Geçerli dosya';

  @override
  String get progressOverall => 'Toplam';

  @override
  String progressRemaining(String size) {
    return '$size kaldı';
  }

  @override
  String progressSpeed(String speed) {
    return '$speed/sn';
  }

  @override
  String progressEta(String time) {
    return 'ETA $time';
  }

  @override
  String get progressEtaCalculating => 'ETA hesaplanıyor…';

  @override
  String get syncPreviewTitle => 'Akıllı Senkronizasyon';

  @override
  String get syncScanningFiles => 'Dosyalar karşılaştırılıyor…';

  @override
  String get syncSelectingTargets => 'Hedefler hazırlanıyor…';

  @override
  String contextMenuFailed(String reason) {
    return 'Menü açılamadı: $reason';
  }

  @override
  String fileOpenFailed(String name) {
    return 'Açılamadı: $name';
  }

  @override
  String get syncNoTargetSelected =>
      'Eşitlenecek hedef panel bulunamadı. Hedef panelin bağlı ve kaynaktan farklı bir konumda olması gerekir.';

  @override
  String get syncScanningTarget => 'Hedefler aranıyor…';

  @override
  String syncFailedWithReason(String reason) {
    return 'Senkronizasyon başlatılamadı: $reason';
  }

  @override
  String get syncSourcePanel => 'Seçili panel';

  @override
  String get syncDestinationPanel => 'Hedef panel';

  @override
  String syncSelectedSummary(int selected, int total) {
    return '$total dosyanın $selected tanesi seçili';
  }

  @override
  String get syncSelectChanges => 'Farklıları seç';

  @override
  String get syncSelectAll => 'Tümünü seç';

  @override
  String get syncClearAll => 'Tümünü temizle';

  @override
  String syncStartSelected(int count) {
    return 'Senkronize et ($count)';
  }

  @override
  String get syncColumnFile => 'Dosya';

  @override
  String get syncColumnSize => 'Boyut';

  @override
  String get syncColumnModified => 'Değiştirilme';

  @override
  String get syncColumnStatus => 'Karşılaştırma';

  @override
  String get syncStatusNew => 'Yeni';

  @override
  String get syncStatusDifferent => 'Farklı';

  @override
  String get syncStatusEqual => 'Eş';

  @override
  String get syncMissingDestination => 'Hedefte yok';

  @override
  String get syncNoChanges =>
      'Fark bulunamadı. Hedef panel seçili panelle zaten eşleşiyor.';

  @override
  String syncResultSummary(int updated, int created) {
    return 'Senkronizasyon tamamlandı: $updated dosya yenisiyle değiştirildi, $created yeni dosya kopyalandı.';
  }

  @override
  String syncResultFailures(int updated, int created, int failed) {
    return 'Senkronizasyon bitti: $updated dosya yenisiyle değiştirildi, $created yeni dosya kopyalandı, $failed dosya başarısız oldu.';
  }

  @override
  String get syncCancelled => 'Senkronizasyon iptal edildi.';

  @override
  String get syncStatusInaccessible => 'Erişilemiyor';

  @override
  String get syncShowSelectedOnly => 'Yalnız seçilenler';

  @override
  String get syncSearchHint => 'Dosyalarda ara';

  @override
  String get syncSaveJob => 'Görevi kaydet…';

  @override
  String get syncEditJob => 'Senkron görevini düzenle';

  @override
  String get syncJobName => 'Görev adı';

  @override
  String get syncJobNameRequired => 'Bir görev adı girin.';

  @override
  String get syncWeekdayRequired => 'En az bir gün seçin.';

  @override
  String get syncSchedule => 'Zamanlama';

  @override
  String get syncScheduleManual => 'Manuel';

  @override
  String get syncScheduleOnce => 'Bir kez';

  @override
  String get syncScheduleDaily => 'Her gün';

  @override
  String get syncScheduleWeekly => 'Her hafta';

  @override
  String get syncJobEnabled => 'Otomasyon etkin';

  @override
  String get syncRequireWifi => 'Yalnız Wi-Fi ile çalıştır';

  @override
  String get syncAllowMobileData => 'Mobil veriye izin ver';

  @override
  String get syncRequireCharging => 'Yalnız şarj olurken çalıştır';

  @override
  String get weekdayMonday => 'Pzt';

  @override
  String get weekdayTuesday => 'Sal';

  @override
  String get weekdayWednesday => 'Çar';

  @override
  String get weekdayThursday => 'Per';

  @override
  String get weekdayFriday => 'Cum';

  @override
  String get weekdaySaturday => 'Cmt';

  @override
  String get weekdaySunday => 'Paz';

  @override
  String syncJobSaved(String name) {
    return '\"$name\" kaydedildi.';
  }

  @override
  String syncJobNameConflict(String name) {
    return '\"$name\" adlı bir görev zaten var.';
  }

  @override
  String get syncJobsTitle => 'Fir SmartSync';

  @override
  String get syncJobsSubtitle => 'Kayıtlı senkron görevleri';

  @override
  String get syncJobsEmpty => 'Henüz bir senkron görevi kaydedilmedi.';

  @override
  String get syncJobsEmptyHint =>
      'Bir dosya panelinden senkronizasyonu açın, dosyaları seçin ve Görevi kaydet seçeneğini kullanın.';

  @override
  String syncRunSucceeded(int updated, int created) {
    return 'Senkronizasyon tamamlandı: $updated güncellendi, $created oluşturuldu.';
  }

  @override
  String syncRunFailed(int failed) {
    return '$failed dosyanın senkronizasyonu başarısız oldu.';
  }

  @override
  String get syncDeleteJob => 'Senkron görevini sil';

  @override
  String syncDeleteJobConfirm(String name) {
    return '\"$name\" görevi ve zamanlaması silinsin mi?';
  }

  @override
  String syncHistoryFor(String name) {
    return '$name geçmişi';
  }

  @override
  String get syncHistoryEmpty => 'Henüz bir çalışma kaydedilmedi.';

  @override
  String get syncFailedLabel => 'Başarısız';

  @override
  String get syncFailureDetails => 'Hata ayrıntıları';

  @override
  String get syncRunNow => 'Şimdi çalıştır';

  @override
  String get syncHistory => 'Geçmiş';

  @override
  String get panelAdd => 'Panel ekle';

  @override
  String get panelClose => 'Paneli kapat';

  @override
  String panelNumber(int number) {
    return 'Panel $number';
  }

  @override
  String get targetPanels => 'Hedef paneller';

  @override
  String get targetSourcePanel => 'Kaynak panel';

  @override
  String get targetOperationSync => 'Senkron';

  @override
  String targetSelectedSummary(int selected, int total) {
    return '$total hedeften $selected tanesi seçili';
  }

  @override
  String get targetSameLocation => 'Kaynak panelle aynı konum';

  @override
  String get targetConnectionUnavailable => 'Bağlantı kullanılamıyor';

  @override
  String get targetLocalPanelRequired =>
      'Sıkıştırma için yerel bir hedef panel seçin';

  @override
  String get targetContinue => 'Devam et';

  @override
  String get multiTransferResultTitle => 'Aktarım sonuçları';

  @override
  String multiTransferSuccess(int count) {
    return 'Aktarım $count hedef panel için tamamlandı';
  }

  @override
  String multiTransferPartial(int successful, int total) {
    return '$total hedef panelden $successful tanesi başarıyla tamamlandı';
  }

  @override
  String get multiTransferCompleted => 'Tamamlandı';

  @override
  String get multiTransferFailed => 'Başarısız';

  @override
  String get multiTransferCancelled => 'İptal edildi';

  @override
  String get multiTransferSkipped => 'Başlatılmadı';

  @override
  String get multiTransferSourcePreserved =>
      'Bütün hedefler başarıyla tamamlanmadığı için kaynak korundu.';

  @override
  String get multiArchiveResultTitle => 'Sıkıştırma sonuçları';

  @override
  String multiArchiveSuccess(int count) {
    return 'Arşiv $count hedef panelde oluşturuldu';
  }

  @override
  String get archiveLocalSourceRequired =>
      'Sıkıştırma şu anda yalnızca yerel paneldeki dosyaları destekliyor.';

  @override
  String get multiSyncResultTitle => 'Senkron sonuçları';

  @override
  String multiSyncSummary(int successful, int total) {
    return '$total hedef panelden $successful tanesi başarıyla tamamlandı';
  }

  @override
  String get multiSyncCompleted => 'Senkron tamamlandı';

  @override
  String get multiSyncNoChanges => 'Zaten güncel';

  @override
  String get multiSyncFailed => 'Senkron başarısız';

  @override
  String get multiSyncCancelled => 'Senkron iptal edildi';

  @override
  String get multiSyncSkipped => 'Başlatılmadı';

  @override
  String get itemIconChangeAction => 'İkonu değiştir';

  @override
  String get itemIconSearchHint => 'İkon ara';

  @override
  String get itemIconNoMatch => 'Eşleşen ikon yok';

  @override
  String get itemIconReset => 'Varsayılana dön';

  @override
  String get itemIconColor => 'Renk';

  @override
  String get itemIconDefaultColor => 'Varsayılan renk';

  @override
  String get fontsSectionTitle => 'Yazı tipleri';

  @override
  String get fontMenuLabel => 'Menü';

  @override
  String get fontPanelLabel => 'Panel içi';

  @override
  String get fontMenuPickerTitle => 'Menü yazı tipi';

  @override
  String get fontPanelPickerTitle => 'Panel yazı tipi';

  @override
  String get fontSystemDefault => 'Sistem yazı tipi';

  @override
  String get fontSameAsMenu => 'Menü yazı tipiyle aynı';

  @override
  String get fontSearchHint => 'Yazı tipi ara';

  @override
  String get fontListUnavailable => 'Yüklü yazı tipleri okunamadı';

  @override
  String get fontNoMatch => 'Eşleşen yazı tipi yok';

  @override
  String get fontSizeLabel => 'Boyut';

  @override
  String progressPercent(String value) {
    return '%$value';
  }

  @override
  String get progressPhasePreparing => 'Hazırlık';

  @override
  String get progressPhaseTransferring => 'Aktarım';

  @override
  String get progressPhaseFinishing => 'Tamamlama';

  @override
  String get progressPhaseVerifying => 'Doğrulama';

  @override
  String progressTimeAbout(String time) {
    return 'yaklaşık $time';
  }

  @override
  String get progressTimeUnknown => 'süre bilinmiyor';

  @override
  String get progressTimeCalculating => 'süre hesaplanıyor…';

  @override
  String progressDurationHours(String hours, String minutes) {
    return '$hours sa $minutes dk';
  }

  @override
  String progressDurationMinutes(String minutes, String seconds) {
    return '$minutes dk $seconds sn';
  }

  @override
  String progressDurationSeconds(String seconds) {
    return '$seconds sn';
  }

  @override
  String get progressPaused => 'duraklatıldı';

  @override
  String progressFiles(String done, String total) {
    return '$done/$total dosya';
  }

  @override
  String get progressScanning => 'İçerik taranıyor';

  @override
  String progressScanned(String count, String size) {
    return '$count dosya, $size bulundu';
  }

  @override
  String get progressDone => 'Tamamlandı';

  @override
  String get progressFailed => 'Başarısız';

  @override
  String get progressCancelled => 'İptal edildi';

  @override
  String get progressPause => 'Duraklat';

  @override
  String get progressResume => 'Sürdür';

  @override
  String get progressMinimize => 'Arka plana al';

  @override
  String get progressRetryAsAdmin => 'Yönetici yetkisiyle yeniden dene';

  @override
  String progressInaccessible(String paths) {
    return 'Erişilemeyen yollar: $paths';
  }

  @override
  String progressZipping(String done, String total) {
    return '$done/$total öğe sıkıştırılıyor…';
  }

  @override
  String progressUnzipping(String count) {
    return '$count öğe arşivden çıkarılıyor…';
  }

  @override
  String get progressSyncing => 'Eşitleniyor…';

  @override
  String get progressReading => 'Okunuyor…';

  @override
  String get progressWriting => 'Yazılıyor…';

  @override
  String get progressRestore => 'Paneli aç';

  @override
  String get assistantTitle => 'Asistan';

  @override
  String get assistantInputHint =>
      'Ne yapayım? Örn: Masaüstündeki raporu Belgeler\'e kopyala';

  @override
  String get assistantSend => 'Gönder';

  @override
  String get assistantThinking => 'Düşünüyor…';

  @override
  String get assistantClear => 'Konuşmayı temizle';

  @override
  String get assistantClose => 'Kapat';

  @override
  String get assistantEmpty =>
      'Dosya işlerini kendi cümlelerinle iste. Her işlem önce sana gösterilir; onaylamadan hiçbir şey yapılmaz.';

  @override
  String get assistantApprove => 'Onayla';

  @override
  String get assistantDecline => 'Vazgeç';

  @override
  String get assistantStatusRunning => 'Çalışıyor…';

  @override
  String get assistantStatusDone => 'Tamamlandı';

  @override
  String assistantStatusFailed(String error) {
    return 'Başarısız: $error';
  }

  @override
  String get assistantStatusDeclined => 'Vazgeçildi';

  @override
  String get assistantProposalCopy => 'Kopyala';

  @override
  String get assistantProposalMove => 'Taşı';

  @override
  String get assistantProposalRename => 'Yeniden adlandır';

  @override
  String get assistantProposalCreateFolder => 'Yeni klasör';

  @override
  String get assistantFieldSource => 'Kaynak';

  @override
  String get assistantFieldTarget => 'Hedef';

  @override
  String get assistantFieldNewName => 'Yeni ad';

  @override
  String get assistantFieldLocation => 'Konum';

  @override
  String get assistantKeepBothNote =>
      'Hedefte aynı adda öğe varsa üzerine yazılmaz; yeni öğe kopya adıyla eklenir.';

  @override
  String assistantRefusalUnknownTool(String detail) {
    return 'Bunu henüz yapamıyorum: $detail';
  }

  @override
  String assistantRefusalMissingArgument(String detail) {
    return 'Bir bilgi eksik kaldı ($detail). İsteği biraz daha açık yazar mısın?';
  }

  @override
  String assistantRefusalNotFound(String detail) {
    return 'Bulunamadı: $detail';
  }

  @override
  String assistantRefusalNotAFolder(String detail) {
    return 'Hedef bir klasör değil: $detail';
  }

  @override
  String assistantRefusalRemote(String detail) {
    return 'Uzak adreslere henüz erişemiyorum: $detail. Hedefi diğer panelde açıp klasörün adını yaz.';
  }

  @override
  String get assistantRefusalMixedSources =>
      'Farklı yerlerdeki öğeleri tek işlemde işleyemiyorum.';

  @override
  String assistantRefusalAlreadyExists(String detail) {
    return 'Bu ad zaten kullanılıyor: $detail';
  }

  @override
  String assistantRefusalInvalidName(String detail) {
    return 'Geçersiz ad: $detail';
  }

  @override
  String get assistantErrorModelMissing =>
      'Model bulunamadı. Ayarlar → Asistan bölümünden bir model seç.';

  @override
  String get assistantErrorServerMissing =>
      'llama-server bulunamadı. Ayarlar → Asistan bölümünden programın yerini seç.';

  @override
  String get assistantErrorStartFailed => 'Model başlatılamadı. Ayrıntı logda.';

  @override
  String get assistantErrorTimeout => 'Model zamanında cevap vermedi.';

  @override
  String get assistantErrorCancelled => 'Durduruldu.';

  @override
  String get assistantStop => 'Durdur';

  @override
  String get assistantErrorServer =>
      'Modelle konuşurken hata oluştu. Ayrıntı logda.';

  @override
  String get assistantErrorUnreachable =>
      'Model servisine ulaşılamadı. Ollama ya da LM Studio açık mı, internetteki bir hizmetse bağlantın var mı bak ve yeniden dene.';

  @override
  String get assistantErrorModelRemoved =>
      'Seçili model artık bulunamıyor. Ayarlar → Asistan bölümünden başka bir model seç.';

  @override
  String get assistantErrorTooLong =>
      'Konuşma bu model için çok uzun. Konuşmayı temizleyip yeniden sor.';

  @override
  String get assistantErrorEmpty =>
      'Model boş cevap verdi. Soruyu başka sözlerle yeniden sor ya da başka bir model seç.';

  @override
  String get assistantSourceModel => 'Cevap veren model';

  @override
  String get assistantSourceOwn => 'Uygulamanın kendi modeli';

  @override
  String get assistantSourceNoTools => 'araç kullanamıyor';

  @override
  String get assistantSourceCloud => 'internette çalışır';

  @override
  String get assistantSourceNone => 'Model seçilmedi';

  @override
  String get assistantSourceOpen => 'Aç';

  @override
  String assistantSourceOpening(String service) {
    return '$service açılıyor…';
  }

  @override
  String assistantSourceNotOpened(String service) {
    return '$service cevap vermedi. Kendin açıp listeyi yenile.';
  }

  @override
  String assistantSourceInstalled(String service) {
    return '$service kurulu ama kapalı.';
  }

  @override
  String get assistantSourceLmStudioServerOff =>
      'LM Studio kurulu ama sunucusu kapalı. Developer sekmesinden aç.';

  @override
  String get assistantSourceGuide =>
      'Asistan için bir model gerekir. Üç yoldan biri yeter:\n• Ollama (ollama.com): kur, sonra bir model indir; örneğin qwen3.5:4b.\n• LM Studio (lmstudio.ai): kur, bir model indir ve sunucusunu aç.\n• Claude ya da OpenAI uyumlu bir hizmet: adresini ve anahtarını ekle.\nİlk ikisi bu bilgisayarda çalışır; sonuncusu yazdıklarını internete gönderir.';

  @override
  String get assistantSourceRefresh => 'Listeyi yenile';

  @override
  String assistantSourceLooking(String service) {
    return '$service aranıyor…';
  }

  @override
  String assistantSourceFound(String service, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$service: $count model bulundu.',
      zero: '$service açık ama modeli yok.',
    );
    return '$_temp0';
  }

  @override
  String assistantSourceClosed(String service) {
    return '$service kapalı ya da kurulu değil.';
  }

  @override
  String get assistantErrorContextTooSmall =>
      'Model LM Studio\'da küçük bağlamla yüklü. Modeli orada bellekten çıkarıp yeniden sor; asistan onu doğru ayarla kendisi yükler.';

  @override
  String get assistantSourceLmStudioClosed =>
      'LM Studio\'ya ulaşılamadı. Kuruluysa Developer sekmesinden sunucusunu aç.';

  @override
  String assistantSourceNeedsKey(String service) {
    return '$service anahtar istiyor; bu henüz desteklenmiyor.';
  }

  @override
  String assistantSourceUnsupported(String service) {
    return '$service beklenmeyen cevap verdi. Sürümü eski olabilir; güncelleyip yeniden dene.';
  }

  @override
  String get assistantErrorRefused =>
      'Model bu isteği güvenlik kuralları nedeniyle yanıtlamadı. Başka sözlerle sor ya da başka bir model seç.';

  @override
  String get assistantErrorKeyRejected =>
      'Hizmet anahtarı kabul etmedi. Anahtarı denetle ya da yenisini al.';

  @override
  String get assistantErrorOutOfCredit => 'Hizmetteki kredin bitmiş.';

  @override
  String get assistantErrorRateLimited =>
      'Hizmetin kullanım sınırına ulaşıldı. Biraz sonra yeniden dene.';

  @override
  String assistantErrorRateLimitedWait(int seconds) {
    return 'Hizmetin kullanım sınırına ulaşıldı. $seconds saniye sonra yeniden dene.';
  }

  @override
  String get assistantSourceGone => 'Silinmiş hizmet';

  @override
  String get assistantPlaceHere => 'bu bilgisayarda';

  @override
  String get assistantPlaceNetwork => 'yerel ağda';

  @override
  String get assistantPlaceInternet => 'internet';

  @override
  String assistantDataTitle(String name) {
    return '$name hizmetine veri gönderilsin mi?';
  }

  @override
  String assistantDataSent(String host) {
    return 'Bu modeli kullanırsan soruların, açıklamasını istediğin hatalar ve bu sohbetteki önceki mesajlar $host adresine gider. İşlem izni de verirsen açık klasörlerin yolları ile kayıtlı iş ve bağlantı adları da gidebilir. Bağlantı parolaların gönderilmez.';
  }

  @override
  String get assistantDataTerms =>
      'Ücretsiz hizmetler yazdıklarını saklayabilir ya da model eğitiminde kullanabilir. Göndermeden önce hizmetin koşullarına bak.';

  @override
  String get assistantDataActions =>
      'Bu izin bilgisayarında işlem yapmasına yetmez; gerektiğinde o ayrıca sorulur.';

  @override
  String get assistantDataAllow => 'İzin ver';

  @override
  String assistantPermissionData(String name) {
    return '$name: veri gönderme';
  }

  @override
  String get assistantPermissionDataHint =>
      'Kapalıyken bu hizmete hiçbir şey gönderilmez.';

  @override
  String assistantPermissionActions(String name) {
    return '$name: bu bilgisayarda tarama ve işlem';
  }

  @override
  String get assistantPermissionActionsHint =>
      'Açıkken tarama ve işlem önerebilir; her işlem yine senin onayını bekler.';

  @override
  String assistantActionsAsk(String name) {
    return 'Soruna göre $name bu bilgisayarda tarama yapabilir, listelere bakabilir ve işlem önerebilir. Bulduğu bilgiler hizmete gidebilir. İzin veriyor musun? Her işlem yine ayrıca onayını bekler.';
  }

  @override
  String get assistantActionsOnce => 'Yalnızca bu kez';

  @override
  String get assistantActionsAlways => 'Bu hizmet için hep';

  @override
  String get assistantActionsNo => 'Hayır';

  @override
  String assistantActionsOnceGiven(String name) {
    return '$name için yalnızca bu soruda tarama ve işlem izni verdin.';
  }

  @override
  String assistantActionsAlwaysGiven(String name) {
    return '$name için tarama ve işlem izni verdin. Ayarlar → Asistan bölümünden geri alabilirsin.';
  }

  @override
  String assistantActionsNotGiven(String name) {
    return '$name için izin vermedin; bu sohbette yalnızca yazıyla cevap verir.';
  }

  @override
  String get assistantErrorDataNotAllowed =>
      'Bu hizmete veri gönderme izni yok. Ayarlar → Asistan bölümünden izin verebilirsin.';

  @override
  String get assistantErrorActionsNotAllowed =>
      'Bu hizmetin bu bilgisayarda tarama ve işlem izni yok; hiçbir şey yapılmadı.';

  @override
  String get assistantServicesTitle => 'Claude ve OpenAI uyumlu hizmetler';

  @override
  String get assistantServicesHint =>
      'Adresini ve anahtarını gir, çalıştığını dene. Sonra yukarıdaki listeden seç.';

  @override
  String get assistantServiceAdd => 'Hizmet ekle';

  @override
  String get assistantServiceEdit => 'Hizmeti düzenle';

  @override
  String get assistantServiceRemove => 'Hizmeti sil';

  @override
  String assistantServiceRemoveAsk(String name) {
    return '$name ve kayıtlı anahtarı silinsin mi?';
  }

  @override
  String get assistantServiceToolsYes => 'araç çağırabiliyor';

  @override
  String get assistantServiceToolsNo => 'yalnızca sohbet';

  @override
  String get assistantServiceNotTried => 'denenmedi';

  @override
  String get assistantServiceTemplate => 'Hazır ayar';

  @override
  String get assistantServiceTemplateOther => 'Diğer';

  @override
  String get assistantServiceName => 'Ad';

  @override
  String get assistantServiceAddress => 'Adres (URL)';

  @override
  String assistantServiceAddressUsed(String address) {
    return 'Kullanılacak adres: $address';
  }

  @override
  String get assistantServiceAddressInvalid => 'Bu bir https adresi değil.';

  @override
  String get assistantServiceAddressSecret =>
      'Adresin içinde kullanıcı adı, anahtar ya da soru işaretiyle başlayan ek olamaz. Anahtarı kendi alanına yaz.';

  @override
  String get assistantServiceAddressPlain =>
      'İnternetteki bir adres https ile başlamalı.';

  @override
  String get assistantServiceKey => 'API anahtarı (gerekiyorsa)';

  @override
  String get assistantServiceKeyKept =>
      'Kayıtlı anahtar varsa boş bırakınca korunur; adres başka bir sunucuya geçerse silinir.';

  @override
  String get assistantServiceKeyInvalid =>
      'Anahtarda boşluk ya da geçersiz karakter var.';

  @override
  String get assistantServiceKeyPlain =>
      'Anahtar şifresiz adrese gönderilmez. https kullan ya da anahtarı boş bırak.';

  @override
  String get assistantServiceKeyPage => 'Anahtar sayfasını aç';

  @override
  String get assistantServiceKeySession =>
      'Anahtar zincirine ulaşılamadı. Anahtar yalnızca uygulama kapanana kadar kullanılacak.';

  @override
  String get assistantServiceModel => 'Model';

  @override
  String get assistantServiceModelHint => 'Listeden seç ya da adını yaz.';

  @override
  String get assistantServiceGetModels => 'Modelleri getir';

  @override
  String assistantServiceModelsFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count model bulundu.',
    );
    return '$_temp0';
  }

  @override
  String get assistantServiceNoPrices => 'Hizmet ücret bilgisi vermiyor.';

  @override
  String get assistantServiceNoList =>
      'Hizmet model listesi vermiyor. Model adını elle yaz.';

  @override
  String get assistantServiceFreeOnly => 'Yalnızca ücretsiz';

  @override
  String get assistantServiceTry => 'Bağlantıyı dene (birkaç yüz token harcar)';

  @override
  String get assistantServiceAsking => 'Hizmete soruluyor…';

  @override
  String get assistantServiceWorks => 'Çalışıyor. Model araç çağırabiliyor.';

  @override
  String get assistantServiceWorksNoTools =>
      'Cevap veriyor ama araç çağırmadı; yalnızca sohbet için kullanılabilir.';

  @override
  String get assistantServiceUnreachable =>
      'Hizmete güvenli bağlantı kurulamadı. Adresi ve internet bağlantını denetle.';

  @override
  String get assistantServiceNotFound =>
      'Hizmet bu modeli ya da adresi bulamadı.';

  @override
  String get assistantSettingsTitle => 'Asistan (deneysel)';

  @override
  String get assistantSettingsEnable => 'Asistanı göster';

  @override
  String get assistantSettingsEnableHint =>
      'Bu bilgisayardaki bir model hiçbir şeyi dışarı göndermez. İnternetteki bir hizmet için önce izin istenir.';

  @override
  String get assistantSettingsModel => 'Model dosyası';

  @override
  String get assistantSettingsServer => 'llama-server programı';

  @override
  String get assistantSettingsDefault => 'Varsayılan konum';

  @override
  String get assistantSettingsAuto => 'Otomatik bulunur';

  @override
  String get assistantSettingsChoose => 'Seç';

  @override
  String get assistantSettingsReset => 'Varsayılana dön';

  @override
  String assistantModelMissing(String size) {
    return 'Model henüz bu bilgisayarda yok ($size).';
  }

  @override
  String get assistantModelReady => 'Model hazır.';

  @override
  String get assistantModelChecking => 'Model denetleniyor…';

  @override
  String get assistantModelDownload => 'Modeli indir';

  @override
  String get assistantModelRetry => 'Yeniden dene';

  @override
  String get assistantModelCancel => 'Durdur';

  @override
  String assistantModelDownloading(String done, String total) {
    return 'Model indiriliyor: $done / $total';
  }

  @override
  String get assistantModelResumeNote =>
      'Durdurulan indirme kaldığı yerden devam eder.';

  @override
  String get assistantModelFailedNetwork =>
      'İndirme yarıda kaldı; bağlantıyı denetleyip yeniden dene. Kaldığı yerden devam eder.';

  @override
  String get assistantModelFailedIntegrity =>
      'İndirilen dosya bozuktu ve silindi. Yeniden dene.';

  @override
  String get assistantModelFailedStorage =>
      'Model kaydedilemedi. Diskte yeterli boş yer var mı?';

  @override
  String get assistantOfferTitle => 'Asistan';

  @override
  String get assistantOfferBody =>
      'Fir File Manager\'da dosya işlerini kendi cümlelerinle isteyebileceğin bir asistan var. Her işlemi önce sana gösterir.\n\nBunun için bir model seçersin: bu bilgisayardaki Ollama ya da LM Studio\'nun bir modeli veya anahtarını girdiğin bir hizmet. Uygulama kendiliğinden bir şey indirmez ve internete bir şey göndermez.\n\nİstemezsen uygulama asistansız çalışır. Sonradan Ayarlar → Asistan bölümünden açabilirsin.';

  @override
  String get assistantOfferOpen => 'Asistanı aç';

  @override
  String get assistantOfferSkip => 'Şimdi değil';

  @override
  String get assistantSettingsModelFolder => 'İndirme klasörü';

  @override
  String get assistantSettingsAppFolder => 'Uygulamanın kendi klasörü';

  @override
  String get assistantSettingsFolderNote =>
      'Önceden indirilen model yerinde kalır; yeni klasöre taşı ya da yeniden indir.';

  @override
  String get assistantAsk => 'Asistana sor';

  @override
  String get assistantExplainCaption => 'Bu hata ne anlama geliyor?';

  @override
  String assistantRefusalInvalidSchedule(String detail) {
    return 'Zaman anlaşılamadı: $detail. Saati SS:DD biçiminde, günü ya da tarihi açıkça yazar mısın?';
  }

  @override
  String assistantRefusalJobNotFound(String detail) {
    return 'Bu adda kayıtlı iş yok: $detail';
  }

  @override
  String assistantRefusalJobNameTaken(String detail) {
    return 'Bu adda bir kayıtlı iş zaten var: $detail';
  }

  @override
  String assistantRefusalSameFolder(String detail) {
    return 'Hedef, kaynak klasörün kendisi ya da içinde: $detail';
  }

  @override
  String get assistantProposalSaveJob => 'Kayıtlı iş oluştur';

  @override
  String get assistantProposalRunJob => 'Kayıtlı işi çalıştır';

  @override
  String get assistantFieldName => 'Ad';

  @override
  String get assistantFieldSchedule => 'Zaman';

  @override
  String get assistantScheduleManual => 'Elle, sen çalıştırınca';

  @override
  String assistantScheduleDaily(String time) {
    return 'Her gün $time';
  }

  @override
  String assistantScheduleWeekly(String days, String time) {
    return 'Her $days $time';
  }

  @override
  String assistantScheduleOnce(String date) {
    return 'Bir kez, $date';
  }

  @override
  String get assistantSaveJobNote =>
      'Yeni ve değişen dosyalar hedefe kopyalanır; hedefte hiçbir şey silinmez. Zamanlanan iş uygulama kapalıyken de çalışır.';

  @override
  String get assistantJobsTitle => 'Kayıtlı işler';

  @override
  String get assistantJobsEmpty => 'Henüz kayıtlı iş yok.';

  @override
  String assistantJobNext(String date) {
    return 'Sonraki çalışma: $date';
  }

  @override
  String assistantJobLast(String date, String outcome) {
    return 'Son çalışma: $date, $outcome';
  }

  @override
  String assistantReportTitle(String name) {
    return 'Rapor: $name';
  }

  @override
  String get assistantReportNone => 'Bu iş henüz çalışmadı.';

  @override
  String get assistantReportNoneAny => 'Henüz hiçbir kayıtlı iş çalışmadı.';

  @override
  String get assistantOutcomeSuccess => 'başarılı';

  @override
  String get assistantOutcomePartial => 'hatalarla tamamlandı';

  @override
  String get assistantOutcomeFailed => 'başarısız';

  @override
  String get assistantOutcomeCancelled => 'iptal edildi';

  @override
  String assistantReportCounts(
    String scanned,
    String created,
    String updated,
    String failed,
  ) {
    return '$scanned dosya denetlendi, $created yeni, $updated güncellendi, $failed hata';
  }

  @override
  String assistantReportTransfer(String size, String duration) {
    return '$size kopyalandı, $duration sürdü';
  }

  @override
  String assistantReportMoreFailures(String count) {
    return 've $count tane daha';
  }

  @override
  String get assistantMakeJob => 'Kayıtlı iş yap';

  @override
  String assistantMakeJobDraft(String source, String destination) {
    return '$source klasörünü $destination klasörüne her gün 02:00\'de eşitleyen kayıtlı iş oluştur';
  }

  @override
  String assistantRefusalUnknownConnectionType(String detail) {
    return 'Bağlantı türü anlaşılamadı: $detail. SFTP, FTP, WebDAV, SMB ya da bir bulut sürücüsü mü?';
  }

  @override
  String assistantRefusalInvalidAddress(String detail) {
    return 'Bu sunucu adresi kullanılamıyor: $detail';
  }

  @override
  String assistantRefusalInvalidPort(String detail) {
    return 'Port 1 ile 65535 arasında bir sayı olmalı: $detail';
  }

  @override
  String assistantRefusalConnectionExists(String detail) {
    return 'Bu bağlantı zaten kayıtlı: $detail';
  }

  @override
  String get assistantProposalConnection => 'Yeni bağlantı';

  @override
  String get assistantProposalScan => 'Yerel ağı tara';

  @override
  String get assistantScanNote =>
      'Bu bilgisayarın ağındaki cihazlarda dosya sunucusu portları (21, 22, 443, 445, 8080) denenir. Birkaç saniye sürer.';

  @override
  String get assistantFieldType => 'Tür';

  @override
  String get assistantFieldAddress => 'Adres';

  @override
  String get assistantFieldUser => 'Kullanıcı';

  @override
  String get assistantFieldFolder => 'Klasör';

  @override
  String get assistantConnectionPasswordNote =>
      'Parolayı açılan pencerede sen yazarsın; asistan parolanı görmez.';

  @override
  String get assistantConnectionCloudNote =>
      'Hesabına tarayıcıda giriş yaparsın; asistan bu bilgileri görmez.';

  @override
  String get assistantOpenForm => 'Formu aç';

  @override
  String get assistantConnectionSaved =>
      'Bağlantı kaydedildi. Soldaki bağlantılardan açabilirsin.';

  @override
  String get assistantConnectionsTitle => 'Kayıtlı bağlantılar';

  @override
  String get assistantConnectionsEmpty => 'Henüz kayıtlı bağlantı yok.';

  @override
  String get assistantScanTitle => 'Ağda bulunanlar';

  @override
  String get assistantScanEmpty =>
      'Dosya sunucusu bulunamadı. Cihaz açık ve aynı ağda mı?';

  @override
  String get assistantScanPrepare => 'Hazırla';

  @override
  String get assistantScanSaved => 'Kayıtlı';

  @override
  String get assistantScanWebHint =>
      '443 ve 8080 her web sunucusunda açıktır; WebDAV olmayabilir.';

  @override
  String assistantRefusalUnknownSetting(String detail) {
    return 'Asistan bu ayarı değiştiremiyor: $detail. Bunun için Ayarlar\'ı aç.';
  }

  @override
  String assistantRefusalInvalidSettingValue(String detail) {
    return 'Bu ayar bu değeri alamıyor: $detail';
  }

  @override
  String assistantRefusalSettingUnchanged(String detail) {
    return 'Ayar zaten bu değerde: $detail';
  }

  @override
  String get assistantProposalSetting => 'Ayarı değiştir';

  @override
  String get assistantFieldSetting => 'Ayar';

  @override
  String get assistantFieldNow => 'Şu an';

  @override
  String get assistantFieldNew => 'Yeni';

  @override
  String get assistantSettingSinglePanel => 'Tek panel';

  @override
  String get assistantSettingShowHidden => 'Gizli dosyaları göster';

  @override
  String get assistantSettingVerifyCopies => 'Kopyaları doğrula';

  @override
  String get assistantSettingAnimationSounds => 'Animasyon sesleri';

  @override
  String get assistantSettingMenuFontSize => 'Menü yazı boyutu';

  @override
  String get assistantSettingPanelFontSize => 'Panel yazı boyutu';

  @override
  String get assistantSettingSortBy => 'Dosya sıralaması';

  @override
  String get assistantSettingSortAscending => 'Sıralama yönü';

  @override
  String get assistantSettingDriveDisplay => 'Sürücü düğmeleri';

  @override
  String get assistantSettingFilePartSize => 'Dosya bölme parça boyutu (MB)';

  @override
  String get assistantValueOn => 'Açık';

  @override
  String get assistantValueOff => 'Kapalı';

  @override
  String get assistantValueAscending => 'Artan';

  @override
  String get assistantValueDescending => 'Azalan';

  @override
  String get assistantValueSortName => 'Ad';

  @override
  String get assistantValueSortDate => 'Tarih';

  @override
  String get assistantValueSortSize => 'Boyut';

  @override
  String get assistantValueSortType => 'Tür';

  @override
  String get assistantValueIconOnly => 'Yalnız simge';

  @override
  String get assistantValueLabelOnly => 'Yalnız ad';

  @override
  String get assistantValueIconAndLabel => 'Simge ve ad';

  @override
  String get assistantValueSystemLanguage => 'Sistem dili';

  @override
  String get assistantRefusalEmptySearch =>
      'Ne arayayım? Bir ad, tür (fotoğraf, video, belge…), boyut ya da tarih söyle.';

  @override
  String get assistantSearchTitle => 'Dosya arama';

  @override
  String get assistantAnalysisTitle => 'Disk analizi';

  @override
  String assistantTaskScanned(String count) {
    return '$count dosya tarandı';
  }

  @override
  String get assistantTaskStop => 'Durdur';

  @override
  String assistantSearchFound(String count) {
    return '$count dosya bulundu';
  }

  @override
  String get assistantSearchNone => 'Eşleşen dosya yok.';

  @override
  String assistantSearchShowing(String count) {
    return 'En yeni $count tanesi gösteriliyor.';
  }

  @override
  String get assistantRevealHint => 'Klasörünü açmak için bir dosyaya tıkla.';

  @override
  String assistantGapUnreadable(String count) {
    return '$count öğe okunamadı ve atlandı.';
  }

  @override
  String get assistantGapLimit =>
      'Klasörde çok fazla öğe var; yalnızca bir kısmı tarandı.';

  @override
  String get assistantGapStopped => 'Durduruldu; o ana kadar bulunanlar bu.';

  @override
  String assistantTaskFailed(String error) {
    return 'Tamamlanamadı: $error';
  }

  @override
  String assistantAnalysisTotal(String size, String count) {
    return '$count dosyada $size';
  }

  @override
  String assistantAnalysisDisk(String free, String total) {
    return 'Disk: $total alanın $free kadarı boş';
  }

  @override
  String get assistantAnalysisBiggest => 'En büyük öğeler';

  @override
  String get assistantAnalysisLargestFiles => 'En büyük dosyalar';

  @override
  String get assistantAnalysisKinds => 'Türe göre';

  @override
  String assistantAnalysisHidden(String size) {
    return 'Gizli dosyalar: $size';
  }

  @override
  String get assistantKindImage => 'Fotoğraflar';

  @override
  String get assistantKindVideo => 'Videolar';

  @override
  String get assistantKindAudio => 'Ses';

  @override
  String get assistantKindDocument => 'Belgeler';

  @override
  String get assistantKindArchive => 'Arşivler';

  @override
  String get assistantKindOther => 'Diğer';

  @override
  String get assistantRefusalNoPackageManager =>
      'Bu bilgisayarda uygulamanın kullanabileceği bir paket yöneticisi yok. Mac\'te brew.sh adresinden Homebrew\'u kur; Windows\'ta winget, Uygulama Yükleyici ile gelir.';

  @override
  String assistantRefusalPackageNotFound(String detail) {
    return 'Bu adla program bulunamadı: $detail';
  }

  @override
  String assistantRefusalAlreadyInstalled(String detail) {
    return 'Bu program zaten kurulu: $detail';
  }

  @override
  String get assistantProposalInstall => 'Program kur';

  @override
  String get assistantFieldProgram => 'Program';

  @override
  String get assistantFieldAbout => 'Ne işe yarar';

  @override
  String get assistantFieldVersion => 'Sürüm';

  @override
  String get assistantFieldCommand => 'Komut';

  @override
  String assistantInstallNote(String manager) {
    return 'Program internetten indirilir ve $manager ile kurulur. Kurulumla birlikte lisansı da kabul edilmiş olur.';
  }

  @override
  String get assistantInstallAdminNote =>
      'Bu kurulum yönetici parolası isteyebilir; buradan kurulursa başarısız olabilir. Öyle olursa komutu Terminal\'de kendin çalıştır.';

  @override
  String get assistantInstallDone => 'Kuruldu.';

  @override
  String assistantPackagesTitle(String query) {
    return '“$query” için programlar';
  }

  @override
  String get assistantPackagesEmpty => 'Program bulunamadı.';

  @override
  String get assistantPackageInstalled => 'Kurulu';

  @override
  String get assistantPackageInstall => 'Kur';

  @override
  String get assistantPackageApp => 'Uygulama';

  @override
  String get assistantPackageTool => 'Komut satırı aracı';

  @override
  String get assistantRefusalNoMole =>
      'Temizlik ve uygulama kaldırma için Mole gerekiyor ama kurulu değil. “Mole\'u kur” dersen kurarım.';

  @override
  String assistantRefusalAppNotFound(String detail) {
    return 'Bu adla kurulu bir uygulama yok: $detail';
  }

  @override
  String assistantRefusalAppAmbiguous(String detail) {
    return 'Bu ada birden çok uygulama uyuyor, hangisi olduğunu söyle: $detail';
  }

  @override
  String get assistantCleanScanTitle => 'Temizlik taraması';

  @override
  String get assistantCleanScanning =>
      'Mole önbellekleri, günlükleri ve kalıntıları arıyor…';

  @override
  String assistantCleanFound(String size) {
    return 'Yaklaşık $size yer açılabilir';
  }

  @override
  String get assistantCleanNothing => 'Temizlenecek bir şey yok.';

  @override
  String get assistantCleanSystemSkipped =>
      'Sistem önbellekleri atlandı, çünkü yönetici parolası istiyorlar.';

  @override
  String get assistantProposalClean => 'Temizle';

  @override
  String get assistantFieldSpace => 'Yer';

  @override
  String get assistantFieldItems => 'Öğe';

  @override
  String get assistantCleanNote =>
      'Mole bunları çöp kutusuna taşır, oradan geri alınabilir. Yer, çöp kutusu boşaltılınca açılır.';

  @override
  String get assistantCleanDone => 'Temizlendi, dosyalar çöp kutusunda.';

  @override
  String get assistantProposalUninstall => 'Uygulamayı kaldır';

  @override
  String get assistantFieldApp => 'Uygulama';

  @override
  String get assistantFieldFiles => 'Dosyalar';

  @override
  String get assistantUninstallNote =>
      'Uygulama ve kalıntıları çöp kutusuna taşınır, oradan geri alınabilir. Yönetici parolası isteyen bir uygulama buradan kaldırılamaz.';

  @override
  String get assistantUninstallDone => 'Kaldırıldı, çöp kutusunda.';

  @override
  String assistantMoreFiles(String count) {
    return 've $count tane daha';
  }

  @override
  String get assistantProposalCompress => 'Sıkıştır';

  @override
  String get assistantProposalExtract => 'Arşivi aç';

  @override
  String get assistantFieldExcluded => 'Hariç';

  @override
  String get assistantFieldArchive => 'Arşiv';

  @override
  String assistantRefusalArchiveNotLocal(String detail) {
    return 'Arşiv yalnızca bu bilgisayarda oluşturulur ve açılır: $detail';
  }

  @override
  String get assistantRefusalNothingToArchive =>
      'Hariç tutulanlardan sonra arşivlenecek bir şey kalmadı.';

  @override
  String assistantRefusalNotAnArchive(String detail) {
    return 'Zip, tar veya tar.gz arşivi değil: $detail';
  }

  @override
  String get assistantHintUnknownTool =>
      'Bunu uygulamanın kendisinden yapabilirsin: öğeye sağ tıklayıp menüyü aç ya da alttaki düğmeleri kullan.';

  @override
  String get assistantHintMissingArgument =>
      'Neyi ve nereye istediğini tek cümlede yaz; örneğin “Masaüstündeki rapor.pdf\'i Belgeler\'e kopyala”.';

  @override
  String get assistantHintNotFound =>
      'Adı panelde göründüğü gibi yaz ya da tam yolu ver (örn. ~/Belgeler/rapor.pdf). “panel 1”, “panel 2” diyerek paneli seçebilirsin.';

  @override
  String get assistantHintNotAFolder => 'Hedef olarak bir klasör adı yaz.';

  @override
  String get assistantHintMixedSources => 'Her yer için ayrı bir istek yaz.';

  @override
  String get assistantHintAlreadyExists =>
      'Başka bir ad söyle ya da önce var olanın adını değiştir.';

  @override
  String get assistantHintInvalidName =>
      'Adda / \\ : * ? \" < > | işaretleri olmasın.';

  @override
  String get assistantHintJobNotFound =>
      'Adlarını görmek için “Kayıtlı işlerimi göster” de.';

  @override
  String get assistantHintJobNameTaken => 'İşe başka bir ad ver.';

  @override
  String get assistantHintSameFolder =>
      'Hedef olarak kaynak klasörün dışında bir yer seç.';

  @override
  String get assistantHintInvalidAddress =>
      'Adresi 192.168.1.10 ya da nas.local gibi yaz.';

  @override
  String get assistantHintConnectionExists =>
      'Sol kenar çubuğundaki Bağlantılar\'dan açabilirsin.';

  @override
  String get assistantHintInvalidSettingValue =>
      'Bu ayarın alabileceği değerleri sol alttaki Ayarlar\'da görebilirsin.';

  @override
  String get assistantHintPackageNotFound =>
      '“… programını ara” dersen benzer adlı programları listelerim.';

  @override
  String get assistantHintAppNotFound =>
      'Uygulamanın adını Uygulamalar klasöründe göründüğü gibi yaz.';

  @override
  String get assistantHintArchiveNotLocal =>
      'Önce öğeleri bu bilgisayara kopyala, sonra sıkıştır.';

  @override
  String get assistantHintNothingToArchive => 'Daha az öğeyi hariç tut.';

  @override
  String get assistantHintNotAnArchive =>
      'Bir .zip, .tar ya da .tar.gz dosyası seç.';

  @override
  String assistantDidYouMean(String names) {
    return 'Bunu mu demek istedin: $names';
  }

  @override
  String get assistantExplainFailure => 'Neden?';

  @override
  String get assistantRefusalCannotDelete =>
      'Dosya silmem: yanlış bir silme geri alınamayabilir.';

  @override
  String get assistantHintCannotDelete =>
      'Silmek istediklerini panelde seç ve alttaki F8 Sil düğmesine bas. Önce görmek istersen “Masaüstündeki fotoğrafları bul” de, listeleyeyim.';

  @override
  String get assistantRefusalNeedsPassword =>
      'Şifreli ZIP için parola gerekir; ben parola sormam ve almam.';

  @override
  String get assistantHintNeedsPassword =>
      'Öğeleri seç, sağ tıkla ve Sıkıştır > Şifreli ZIP... seçeneğini kullan; parolayı orada kendin girersin.';
}
