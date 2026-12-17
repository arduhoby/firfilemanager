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
      'onay isteme, onayı uygulama kendisi sorar. Yolları kullanıcının yazdığı '
      'gibi kullan, uydurma. Gerekli bilgi eksikse araç çağırmadan sor. Soru, '
      'hata açıklaması veya sohbet için araç çağırma, cevap yaz.';
}
