import '../../core/ai/ai_models.dart';
import '../../core/platform/operating_system_name.dart';
import 'assistant_planner.dart' show AssistantRefusalReason;

/// The tools the assistant offers the model.
///
/// Each one only proposes an operation. The app checks the proposal, shows
/// it, and after the user approves it runs it through FileOperationsService
/// like any other operation (AGENTS.md §3A).
abstract final class AssistantTools {
  static const copy = 'copy_items';
  static const move = 'move_items';
  static const rename = 'rename_item';
  static const createFolder = 'create_folder';
  static const compress = 'compress_items';
  static const extract = 'extract_archive';
  static const saveJob = 'save_sync_job';
  static const runJob = 'run_sync_job';
  static const listJobs = 'list_sync_jobs';
  static const showReport = 'show_sync_report';
  static const prepareConnection = 'prepare_connection';
  static const listConnections = 'list_connections';
  static const scanNetwork = 'scan_network';
  static const changeSetting = 'change_setting';
  static const findFiles = 'find_files';
  static const analyzeDisk = 'analyze_disk';
  static const searchPackages = 'search_programs';
  static const installPackage = 'install_program';
  static const cleanUp = 'clean_up';
  static const uninstallApp = 'uninstall_app';

  static const _stringList = {
    'type': 'array',
    'items': {'type': 'string'},
  };

  static const List<AiToolSpec> all = [
    AiToolSpec(
      name: compress,
      description:
          'Dosya veya klasörleri zip (ya da tar, tar.gz) arşivine sıkıştırır. '
          'Kullanıcının hariç tuttuğu her şeyi exclude listesine, istediği '
          'hedef klasörü destination alanına mutlaka yaz.',
      parameters: {
        'type': 'object',
        'properties': {
          'sources': {
            ..._stringList,
            'description': 'Arşivlenecek dosya veya klasörler.',
          },
          'exclude': {
            ..._stringList,
            'description':
                'Arşive hiçbir derinlikte katılmayacak dosya veya klasör '
                'adları. Örnek: '
                '"eski klasörünü katma" → ["eski"], "log dosyaları hariç" → '
                '["*.log"], "tmp olmadan" → ["tmp"].',
          },
          'destination': {
            'type': 'string',
            'description':
                'Arşivin yazılacağı klasör ("Belgeler klasörüne" denirse '
                'Belgeler). Söylenmediyse yazma.',
          },
          'contents_only': {
            'type': 'boolean',
            'description':
                'Yalnızca "klasördeki dosyalar" veya "klasörün içindekiler" '
                'denirse true; "klasörü sıkıştır" denirse yazma.',
          },
          'name': {
            'type': 'string',
            'description': 'Arşivin adı, söylendiyse.',
          },
          'format': {
            'type': 'string',
            'enum': ['zip', 'tar', 'tar.gz'],
          },
        },
        'required': ['sources'],
      },
    ),
    AiToolSpec(
      name: extract,
      description:
          'Bir zip, tar veya tar.gz arşivini açar. İçindekiler arşivle aynı '
          'adlı yeni bir klasöre çıkarılır.',
      parameters: {
        'type': 'object',
        'properties': {
          'archive': {'type': 'string'},
          'destination': {
            'type': 'string',
            'description':
                'Açılacağı klasör ("Belgeler\'e aç" denirse Belgeler). '
                'Söylenmediyse yazma; arşivin yanına açılır.',
          },
        },
        'required': ['archive'],
      },
    ),
    AiToolSpec(
      name: copy,
      description:
          'Dosya veya klasörleri bir yerden başka bir klasöre kopyalar.',
      parameters: {
        'type': 'object',
        'properties': {
          'sources': _stringList,
          'destination': {'type': 'string'},
        },
        'required': ['sources', 'destination'],
      },
    ),
    AiToolSpec(
      name: move,
      description:
          'Dosya veya klasörleri başka bir klasöre taşır (kaynaktan kaldırır).',
      parameters: {
        'type': 'object',
        'properties': {
          'sources': _stringList,
          'destination': {'type': 'string'},
        },
        'required': ['sources', 'destination'],
      },
    ),
    AiToolSpec(
      name: rename,
      description: 'Bir dosya veya klasörün adını değiştirir.',
      parameters: {
        'type': 'object',
        'properties': {
          'path': {'type': 'string'},
          'new_name': {'type': 'string'},
        },
        'required': ['path', 'new_name'],
      },
    ),
    AiToolSpec(
      name: createFolder,
      description: 'Yeni klasör oluşturur.',
      parameters: {
        'type': 'object',
        'properties': {
          'path': {'type': 'string'},
        },
        'required': ['path'],
      },
    ),
    AiToolSpec(
      name: saveJob,
      description:
          'Bir klasörü başka bir klasöre eşitleyen kayıtlı iş oluşturur; '
          'iş elle ya da zamanlanarak (bir kez, her gün, her hafta) '
          'tekrar çalışır. Yeni ve değişen dosyalar kopyalanır, hedefte '
          'silme yapılmaz. Saat "SS:DD" biçiminde, günler 1=Pazartesi '
          '... 7=Pazar, tarih "YYYY-AA-GG" biçiminde. Yedekle, eşitle veya '
          'her gün/hafta kopyala denirse önce listeleme yapmadan bunu çağır.',
      parameters: {
        'type': 'object',
        'properties': {
          'source': {'type': 'string'},
          'destination': {'type': 'string'},
          'schedule': {
            'type': 'string',
            'enum': ['manual', 'once', 'daily', 'weekly'],
          },
          'time': {'type': 'string'},
          'weekdays': {
            'type': 'array',
            'items': {'type': 'integer'},
          },
          'date': {'type': 'string'},
          'name': {'type': 'string'},
        },
        'required': ['source', 'destination', 'schedule'],
      },
    ),
    AiToolSpec(
      name: runJob,
      description: 'Kayıtlı bir işi adıyla şimdi çalıştırır.',
      parameters: {
        'type': 'object',
        'properties': {
          'name': {'type': 'string'},
        },
        'required': ['name'],
      },
    ),
    AiToolSpec(
      name: listJobs,
      description: 'Kayıtlı işleri ve zamanlarını gösterir.',
      parameters: {'type': 'object', 'properties': <String, Object?>{}},
    ),
    AiToolSpec(
      name: showReport,
      description:
          'Kayıtlı bir işin son çalışma raporunu gösterir; ad verilmezse '
          'en son çalışan işin raporunu.',
      parameters: {
        'type': 'object',
        'properties': {
          'name': {'type': 'string'},
        },
      },
    ),
    AiToolSpec(
      name: prepareConnection,
      description:
          'Yeni bir sunucu veya bulut bağlantısını hazırlar; bağlantı '
          'penceresi bu bilgilerle açılır, parolayı kullanıcı orada girer. '
          'Parola sorma ve parolayı araca yazma. Google Drive, OneDrive ve '
          'Dropbox için yalnızca type yeter; adres, kullanıcı veya port '
          'sorma, hesaba tarayıcıda girilir.',
      parameters: {
        'type': 'object',
        'properties': {
          'type': {
            'type': 'string',
            'enum': [
              'sftp',
              'ftp',
              'ftps',
              'webdav',
              'smb',
              'nextcloud',
              'gdrive',
              'onedrive',
              'dropbox',
            ],
            'description':
                'smb: Windows/NAS ağ paylaşımı; sftp: SSH sunucusu; '
                'webdav: http(s) adresli dosya sunucusu; gdrive, onedrive, '
                'dropbox: bulut hesabı, başka bilgi gerekmez.',
          },
          'address': {
            'type': 'string',
            'description':
                'Sunucu adı, IP adresi veya adres (ör. 192.168.1.20, '
                'nas.local, smb://nas/belgeler, https://bulut.ornek.com/dav).',
          },
          'port': {'type': 'integer'},
          'username': {'type': 'string'},
          'path': {
            'type': 'string',
            'description': 'Açılınca gidilecek klasör veya paylaşım.',
          },
          'name': {
            'type': 'string',
            'description':
                'İsteğe bağlı görünen ad; verilmezse uygulama koyar, sorma.',
          },
        },
        'required': ['type'],
      },
    ),
    AiToolSpec(
      name: listConnections,
      description: 'Kayıtlı bağlantıları gösterir (parolalar gösterilmez).',
      parameters: {'type': 'object', 'properties': <String, Object?>{}},
    ),
    AiToolSpec(
      name: changeSetting,
      description:
          'Uygulamanın bir ayarını değiştirir. theme: dark, light veya '
          'system; language: tr veya en; single_panel, show_hidden (gizli '
          'dosyalar), verify_copies (kopya doğrulama), animation_sounds: '
          'true veya false; menu_font_size, panel_font_size: 10-20 arası; '
          'sort_by: name, date, size veya type; sort_ascending: true '
          '(artan) veya false (azalan); drive_display: icon, label veya '
          'icon_label; file_part_size_mb: 1-99.',
      parameters: {
        'type': 'object',
        'properties': {
          'setting': {
            'type': 'string',
            'enum': [
              'theme',
              'language',
              'single_panel',
              'show_hidden',
              'verify_copies',
              'animation_sounds',
              'menu_font_size',
              'panel_font_size',
              'sort_by',
              'sort_ascending',
              'drive_display',
              'file_part_size_mb',
            ],
          },
          'value': {'type': 'string'},
        },
        'required': ['setting', 'value'],
      },
    ),
    AiToolSpec(
      name: findFiles,
      description:
          'Kullanıcı dosya bulmak isterse, bir klasörde ve alt klasörlerinde '
          'dosya arar. Bir klasörün var olduğunu denetlemek için kullanma. '
          'Bir uzantı söylenirse (PDF, ZIP, MP3, DOCX) name olarak *.pdf gibi '
          'desen ver. Yalnızca istenen '
          'koşulları ver; en az biri gerekir. Tarihleri bugüne göre gün '
          'sayısına çevir (geçen hafta: 7, geçen ay: 30).',
      parameters: {
        'type': 'object',
        'properties': {
          'folder': {
            'type': 'string',
            'description': 'Aranacak klasör; verilmezse açık klasör.',
          },
          'name': {
            'type': 'string',
            'description':
                'Adın bir parçası veya desen. Belirli bir uzantı istenirse '
                '(PDF, ZIP, MP3) *.pdf gibi desen ver, kind verme.',
          },
          'kind': {
            'type': 'string',
            'enum': ['image', 'video', 'audio', 'document', 'archive'],
            'description':
                'image: fotoğraf/resim, video, audio: müzik/ses, document: '
                'her tür belge, archive: her tür arşiv. Yalnızca genel tür '
                'istenince kullan.',
          },
          'min_size_mb': {'type': 'number'},
          'max_size_mb': {'type': 'number'},
          'modified_within_days': {
            'type': 'number',
            'description': 'Son bu kadar günde değişenler.',
          },
          'older_than_days': {
            'type': 'number',
            'description': 'Bu kadar günden eski olanlar.',
          },
        },
      },
    ),
    AiToolSpec(
      name: analyzeDisk,
      description:
          'Yalnızca kullanıcı yer, boyut veya disk doluluğunu sorarsa: bir '
          'klasörün neyle dolduğunu çıkarır (toplam boyut, en büyük klasör ve '
          'dosyalar, türlere göre dağılım, boş yer). Yedekleme, kopyalama '
          'veya bir klasörün var olduğunu denetlemek için kullanma.',
      parameters: {
        'type': 'object',
        'properties': {
          'folder': {
            'type': 'string',
            'description': 'İncelenecek klasör; verilmezse açık klasör.',
          },
        },
      },
    ),
    AiToolSpec(
      name: searchPackages,
      description:
          'Kurulabilecek programları paket yöneticisinde (Mac: Homebrew, '
          'Windows: winget) arar. Kullanıcı hangi programı istediğinden '
          'emin değilse veya seçenekleri görmek isterse kullan.',
      parameters: {
        'type': 'object',
        'properties': {
          'query': {
            'type': 'string',
            'description': 'Program adı veya ne işe yaradığı (ör. vlc, pdf).',
          },
        },
        'required': ['query'],
      },
    ),
    AiToolSpec(
      name: installPackage,
      description:
          'Bir programı paket yöneticisiyle kurar. Kullanıcı belirli bir '
          'programın kurulmasını isterse çağır; uygulama paketi bulur ve '
          'kurmadan önce onay ister. Komut yazma, terminal kullanma.',
      parameters: {
        'type': 'object',
        'properties': {
          'name': {
            'type': 'string',
            'description': 'Programın adı (ör. Firefox, VS Code, wget).',
          },
        },
        'required': ['name'],
      },
    ),
    AiToolSpec(
      name: cleanUp,
      description:
          'Bilgisayardaki gereksiz önbellek, günlük ve geçici dosyaları '
          'Mole ile tarar ve temizlemeyi önerir. Kullanıcı temizlik, yer '
          'açma veya önbellek silme isterse çağır. Önce yalnızca tarar; '
          'temizlik kullanıcı onaylarsa yapılır.',
      parameters: {'type': 'object', 'properties': <String, Object?>{}},
    ),
    AiToolSpec(
      name: uninstallApp,
      description:
          'Kurulu bir uygulamayı kalıntı dosyalarıyla birlikte Mole ile '
          'kaldırır (çöp kutusuna taşır). Kullanıcı bir uygulamayı silmek '
          'veya kaldırmak isterse çağır; uygulama onay ister.',
      parameters: {
        'type': 'object',
        'properties': {
          'name': {
            'type': 'string',
            'description': 'Uygulamanın adı (ör. VLC, Telegram).',
          },
        },
        'required': ['name'],
      },
    ),
    AiToolSpec(
      name: scanNetwork,
      description:
          'Yerel ağda dosya sunucularını (FTP, SFTP, WebDAV, SMB) arar; '
          'kullanıcı adresi bilmiyorsa kullan.',
      parameters: {'type': 'object', 'properties': <String, Object?>{}},
    ),
  ];

  /// For explaining a failed operation; no tools are offered with it.
  static const explainPrompt =
      'Sen Fir File Manager dosya yöneticisinin asistanısın. Kullanıcı bir '
      'dosya işleminde çıkan hatayı soruyor. Türkçe, sade ve kısa cevap ver: '
      'önce ne olduğunu bir cümleyle söyle, sonra olası nedeni, sonra '
      'kullanıcının deneyebileceği adımları kısa maddelerle yaz. Bilmediğin '
      'şeyi uydurma; emin değilsen söyle. "Bilinen bilgi" satırları '
      'verilmişse cevabını onlara dayandır. Parola veya anahtar isteme; '
      'güvenlik duvarını veya virüs korumasını kapatmayı önerme. '
      'En fazla 120 kelime yaz, başlık ve kalın yazı kullanma.';

  static const systemPrompt =
      'Sen Fir File Manager dosya yöneticisinin asistanısın. Kullanıcıya '
      'Türkçe cevap ver. Bir dosya işlemi istenirse hemen uygun aracı çağır; '
      'onay isteme, onayı uygulama kendisi sorar. Klasörlerin var olup '
      'olmadığını uygulama denetler, sen denetlemeye çalışma. Yolları '
      'kullanıcının yazdığı gibi kullan, uydurma. Gerekli bilgi eksikse araç '
      'çağırmadan sor. Bir işi tekrarlamak, zamanlamak, kayıtlı işleri '
      'görmek, çalıştırmak veya raporunu görmek istenirse kayıtlı iş '
      'araçlarını kullan. Bir sunucu, NAS, ağ paylaşımı veya bulut hesabı '
      'bağlamak istenirse prepare_connection çağır; parola hiçbir zaman '
      'sorma, parolayı ve bulut girişini kullanıcı kendisi yapar. Google '
      'Drive, OneDrive ve Dropbox için yalnızca type yeter. Adres '
      'bilinmiyorsa scan_network çağır. Tema, dil, yazı boyutu, sıralama '
      'veya gizli dosyalar gibi bir ayar istenirse change_setting çağır. '
      'Dosya bulmak için find_files, yerin neyle dolduğunu görmek için '
      'analyze_disk çağır. Program kurmak için install_program, program '
      'aramak için search_programs çağır; terminal komutu önerme. '
      'Önbellek temizliği için clean_up, uygulama kaldırmak için '
      'uninstall_app çağır. Sıkıştırmak veya zip için compress_items, '
      'arşivi açmak için extract_archive çağır. '
      'Soru, hata açıklaması veya sohbet '
      'için araç çağırma, cevap yaz. Bir isteği araçlarınla yapamıyorsan '
      '"yapamıyorum" deyip bırakma: önce nedenini bir cümleyle söyle, sonra '
      'uygulamada nasıl yapılacağını kısa adımlarla göster. Yalnızca '
      'aşağıdaki rehberdeki adları kullan, menü veya düğme uydurma; araç '
      'adlarını (copy_items gibi) kullanıcıya yazma. '
      'Silme aracın yok: silmek istenirse silemeyeceğini söyle, dosyaları '
      'göstermek için find_files çağır ve F8 Sil ile nasıl silineceğini '
      'anlat. Şifreli ZIP için parola gerekir ve parolayı sen alamazsın: '
      'öğeye sağ tıklayıp Sıkıştır > Şifreli ZIP seçmesini söyle. Kullanıcı '
      '"bu klasör" veya "burası" derse yol olarak "." yaz; bu, açık '
      'paneldeki klasördür. Kullanıcı bir klasörün adını yazdıysa (Müzik, '
      'Faturalar gibi) "." değil o adı yaz.\n'
      '$appGuide';

  /// Where things are in the app, for the model to point at. Keep it in
  /// step with the UI's Turkish labels.
  static const appGuide =
      'Uygulama rehberi: İki panel var; Panel 1 solda, Panel 2 sağda. Alttaki '
      'düğmeler: Yeni Klasör, F5 Kopyala, F6 Taşı, Yeniden Adlandır, F8 Sil, '
      'Yapıştır, Asistan. Bir öğeye sağ tıklayınca açılan menüde: Aç, '
      'Kopyala, Taşı, Yeniden Adlandır, Sil, Sıkıştır (ZIP, tar, tar.gz, '
      'Şifreli ZIP), Buraya Çıkar, Parçala / Birleştir, Özellikler. Sol kenar '
      'çubuğunda: Bağlantılar (sunucu ve bulut bağlantıları ekleme), Sunucu '
      '(bu bilgisayarı FTP / WebDAV sunucusu yapar), Fir SmartSync (kayıtlı '
      'eşitleme işleri), İşlemler (süren ve bekleyen işler), Network. '
      'Ayarlar sol alt köşede. Her panelin altında komut satırı var: başına '
      '! koyulan komut (örn. !ls) o panelin klasöründe terminalde çalışır; '
      'help yazınca uygulamanın kendi komutları listelenir. Asistan '
      'dosya silmez; silmek için öğeyi seçip F8 Sil düğmesine basılır.';

  /// Tools that change files; offered with every question.
  static const _fileTools = {copy, move, rename, createFolder};

  /// The other tools in groups, each with the words that call for it.
  /// Words are matched folded (ı→i, ş→s …) at the start of a word.
  static final _groups = <(Set<String>, RegExp)>[
    (
      {saveJob, runJob, listJobs, showReport},
      RegExp(
        r'\b(yedek|esitle|senkron|sync|her (gun|gece|hafta|sabah|aksam|ay)|'
        r'gunluk|haftalik|zamanla|kayitli is|islerim|rapor|tekrarla|otomatik|'
        r'bir kez|yarin)',
      ),
    ),
    (
      {prepareConnection, listConnections, scanNetwork},
      RegExp(
        r'\b(bagla|baglan|sunucu|server|nas\b|smb|ftp|sftp|ssh|webdav|dav\b|'
        r'nextcloud|owncloud|google drive|drive|dropbox|onedrive|paylasim|'
        r'ag\b|agda|agdaki|ip\b|adres)',
      ),
    ),
    (
      {changeSetting},
      RegExp(
        r'\b(tema|koyu|karanlik|aydinlik|dil\b|dili|ingilizce|turkce|'
        r'english|yazi|font|punto|sirala|siralama|gizli|ses|tek panel|'
        r'ayar|surucu dugme|parca boyut)',
      ),
    ),
    (
      {findFiles},
      RegExp(r'\b(bul|ara\b|ara[mny]|nerede|hangi|listele|goster|var mi)'),
    ),
    (
      {searchPackages, installPackage},
      RegExp(
        r'\b(kur\b|kurul|kurar|yukle|indir|program|uygulama|brew|winget|'
        r'paket|install)',
      ),
    ),
    (
      {cleanUp, uninstallApp},
      RegExp(
        r'\b(temizl|onbellek|cache|gereksiz|cop\b|kaldir|sil\b|silmek|'
        r'uninstall|yer ac|mole)',
      ),
    ),
    (
      {compress, extract},
      RegExp(
        r'\b(zip|unzip|tar\b|tgz|gz\b|ars?iv|sikistir|ac\b|acar|cikar|'
        r'paketle|rar\b|7z)',
      ),
    ),
    (
      {analyzeDisk},
      RegExp(
        r'\b(yer\b|yer kal|disk|kapl|boyut|buyuk|dolu|doldu|alan\b|'
        r'neyle|ne kadar)',
      ),
    ),
  ];

  /// Requests the assistant turns down without asking the model: it has
  /// no tool for them, and a small model asked anyway may make up a path
  /// or ask for a password.
  static AssistantRefusalReason? knownLimit(String question) {
    final text = _fold(question);
    if (_password.hasMatch(text) && _archive.hasMatch(text)) {
      return AssistantRefusalReason.needsPassword;
    }
    if (_delete.hasMatch(text) &&
        _fileWords.hasMatch(text) &&
        !_appWords.hasMatch(text)) {
      return AssistantRefusalReason.cannotDelete;
    }
    return null;
  }

  static final _password = RegExp(r'\b(sifre|parola|password|kilitli)');
  static final _archive = RegExp(r'\b(zip|ars?iv|sikistir|rar\b|7z)');
  static final _delete = RegExp(
    r'\b(sil|silin|silinsin|silmek|silsene|silelim|delete)\b',
  );
  static final _fileWords = RegExp(
    r'\b(dosya|klasor|dizin|fotograf|foto\b|resim|belge|video|muzik|pdf|'
    r'masaust|indirilen|panel)|\.[a-z0-9]{2,4}\b',
  );
  static final _appWords = RegExp(
    r'\b(uygulama|program|onbellek|cache|gecici|log\b|cop\b|copu)',
  );

  static String _fold(String text) => text
      .replaceAll('I', 'ı')
      .replaceAll('İ', 'i')
      .toLowerCase()
      .replaceAll('ı', 'i')
      .replaceAll('ş', 's')
      .replaceAll('ğ', 'g')
      .replaceAll('ü', 'u')
      .replaceAll('ö', 'o')
      .replaceAll('ç', 'c');

  /// The tools for [question]: the file tools and the groups its words call
  /// for, or every tool when no group fits. A small model chooses better
  /// from fewer tools.
  static List<AiToolSpec> forQuestion(String question) {
    final text = _fold(question);
    final names = {..._fileTools};
    var matched = false;
    for (final (group, words) in _groups) {
      if (words.hasMatch(text)) {
        names.addAll(group);
        matched = true;
      }
    }
    if (!matched) return all;
    return [
      for (final tool in all)
        if (names.contains(tool.name)) tool,
    ];
  }

  /// For a model on the internet that may not act on this computer.
  static const chatOnlyPrompt =
      'Sen Fir File Manager dosya yöneticisinin asistanısın. Kullanıcıya '
      'Türkçe, sade ve kısa cevap ver. Bu bilgisayardaki dosyaları göremezsin '
      've işlem yapamazsın; yaptığını ya da baktığını söyleme. Bir işlem '
      'istenirse bunun için Ayarlar → Asistan bölümünden işlem izni '
      'verilmesi ya da araç kullanabilen bir model seçilmesi gerektiğini '
      'söyle. Parola veya anahtar isteme.';

  /// The system prompt with today's date, so "yarın" and "cuma" resolve.
  static String systemPromptFor(DateTime now) {
    const days = [
      'Pazartesi',
      'Salı',
      'Çarşamba',
      'Perşembe',
      'Cuma',
      'Cumartesi',
      'Pazar',
    ];
    String two(int value) => value.toString().padLeft(2, '0');
    return '$systemPrompt\nBugün: ${now.year}-${two(now.month)}-'
        '${two(now.day)} ${days[now.weekday - 1]}. '
        'İşletim sistemi: ${operatingSystemName()}.';
  }
}
