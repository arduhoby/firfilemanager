import '../../core/ai/ai_models.dart';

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
  static const saveJob = 'save_sync_job';
  static const runJob = 'run_sync_job';
  static const listJobs = 'list_sync_jobs';
  static const showReport = 'show_sync_report';
  static const prepareConnection = 'prepare_connection';
  static const listConnections = 'list_connections';
  static const scanNetwork = 'scan_network';
  static const changeSetting = 'change_setting';

  static const _stringList = {
    'type': 'array',
    'items': {'type': 'string'},
  };

  static const List<AiToolSpec> all = [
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
      'Soru, hata açıklaması veya sohbet '
      'için araç çağırma, cevap yaz.';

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
        '${two(now.day)} ${days[now.weekday - 1]}.';
  }
}
