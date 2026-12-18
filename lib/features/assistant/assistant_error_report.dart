import 'package:flutter/foundation.dart';

/// A failure the user asks the assistant to explain: the message, and
/// where it happened when that is known.
@immutable
class AssistantErrorReport {
  const AssistantErrorReport({
    required this.message,
    this.operation,
    this.source,
    this.target,
  });

  final String message;

  /// The operation's name, such as `copy` or `sync`.
  final String? operation;

  /// The source and target as the progress panel names them, such as
  /// "Yerel" or "WebDAV · nas".
  final String? source;
  final String? target;

  /// What the model reads. Secrets are removed first.
  String toPrompt() {
    final lines = <String>[
      if (operation != null) 'İşlem: $operation',
      if (source != null) 'Kaynak: ${redactSecrets(source!)}',
      if (target != null) 'Hedef: ${redactSecrets(target!)}',
      'Hata: ${redactSecrets(message)}',
      for (final hint in errorHints(message)) 'Bilinen bilgi: $hint',
    ];
    return lines.join('\n');
  }
}

/// What the error codes in [message] are known to mean. A small model
/// guesses less with these facts in front of it.
List<String> errorHints(String message) => [
  for (final (pattern, hint) in _hints)
    if (pattern.hasMatch(message)) hint,
];

final _hints = <(RegExp, String)>[
  (
    RegExp(r'\b423\b|locked', caseSensitive: false),
    'HTTP 423: WebDAV sunucusu dosyayı kilitli tutuyor; dosya başka bir '
        'istemcide açık olabilir ya da önceki bir yükleme kilidi bırakmamış '
        'olabilir. Kilit genellikle birkaç dakika içinde kendiliğinden kalkar.',
  ),
  (
    RegExp(r'\b401\b|unauthori[sz]ed', caseSensitive: false),
    'HTTP 401: kullanıcı adı veya parola kabul edilmedi; bağlantı '
        'ayarlarındaki bilgiler denetlenmeli.',
  ),
  (
    RegExp(r'\b403\b|forbidden', caseSensitive: false),
    'HTTP 403: sunucu bu kullanıcıya o klasörde izin vermiyor.',
  ),
  (
    RegExp(r'\b507\b|insufficient storage', caseSensitive: false),
    'HTTP 507: sunucudaki depolama alanı ya da kota dolu.',
  ),
  (
    RegExp(
      r'timed out|errno = (60|110)\b|ETIMEDOUT|timeout',
      caseSensitive: false,
    ),
    'Zaman aşımı: karşı taraf belirtilen sürede cevap vermedi; sunucu '
        'kapalı, ağ bağlantısı kopuk ya da adres yanlış olabilir.',
  ),
  (
    RegExp(
      r'connection refused|errno = (61|111)\b|ECONNREFUSED',
      caseSensitive: false,
    ),
    'Bağlantı reddedildi: adrese ulaşıldı ama o portta çalışan bir hizmet '
        'yok; port numarası ya da sunucudaki hizmet denetlenmeli.',
  ),
  (
    RegExp(
      r'failed host lookup|nodename nor servname|name or service not known',
      caseSensitive: false,
    ),
    'Sunucu adı çözülemedi: adres yanlış yazılmış ya da DNS/ağ bağlantısı '
        'yok.',
  ),
  (
    RegExp(r'port = 445\b|\bsmb\b', caseSensitive: false),
    'Port 445 SMB (Windows dosya paylaşımı) bağlantısıdır.',
  ),
  (
    RegExp(
      r'permission denied|errno = (1|13)\b|EACCES|EPERM|access denied',
      caseSensitive: false,
    ),
    'İzin hatası: bu kullanıcının o dosyaya veya klasöre yazma/okuma izni '
        'yok, ya da disk salt okunur bağlanmış. macOS korunan klasörler için '
        'Sistem Ayarları > Gizlilik ve Güvenlik > Tam Disk Erişimi izni '
        'gerekebilir.',
  ),
  (
    RegExp(
      r'no space left|errno = 28\b|ENOSPC|disk full',
      caseSensitive: false,
    ),
    'Disk dolu: hedef diskte yeterli boş yer yok; yer açmak ya da başka bir '
        'hedef seçmek gerekir.',
  ),
  (
    RegExp(
      r'no such file|errno = 2\b|ENOENT|not found|\b404\b',
      caseSensitive: false,
    ),
    'Bulunamadı: dosya ya da klasör silinmiş, taşınmış veya adı değişmiş.',
  ),
  (
    RegExp(
      r'connection reset|broken pipe|errno = (32|54|104)\b',
      caseSensitive: false,
    ),
    'Bağlantı yarıda kesildi: ağ ya da sunucu işlemi aniden bitirdi; '
        'yeniden denemek çoğu zaman yeter.',
  ),
];

final _urlCredentials = RegExp(r'([a-zA-Z][a-zA-Z0-9+.-]*://)[^/\s@]+@');
final _authorization = RegExp(
  r'(authorization\s*[:=]\s*)(\S+\s+)?\S+',
  caseSensitive: false,
);
final _bearer = RegExp(r'(bearer\s+)\S+', caseSensitive: false);
final _secretField = RegExp(
  r'((?:password|passwd|pwd|parola|şifre|sifre|token|secret|api[_-]?key|'
  r'access[_-]?key|client[_-]?secret)\s*[:=]\s*)("[^"]*"|\S+)',
  caseSensitive: false,
);

/// Removes passwords, tokens and authorization headers from text that is
/// going to the model or the screen. The model runs on this computer, but
/// AGENTS.md forbids showing secrets anywhere.
String redactSecrets(String text) => text
    .replaceAllMapped(_urlCredentials, (m) => '${m[1]}***@')
    .replaceAllMapped(_authorization, (m) => '${m[1]}***')
    .replaceAllMapped(_bearer, (m) => '${m[1]}***')
    .replaceAllMapped(_secretField, (m) => '${m[1]}***');
