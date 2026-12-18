// Runs the real local model through llama-server. Opt-in: set FIR_AI_MODEL
// to a GGUF file (and FIR_AI_SERVER when llama-server is not on the PATH).
import 'dart:io';

import 'package:fir_file_manager/core/ai/ai_models.dart';
import 'package:fir_file_manager/core/ai/local_model_service.dart';
import 'package:flutter_test/flutter_test.dart';

const _tools = [
  AiToolSpec(
    name: 'install_program',
    description: 'Programı platformun paket yöneticisiyle kurar.',
    parameters: {
      'type': 'object',
      'properties': {
        'name': {'type': 'string'},
      },
      'required': ['name'],
    },
  ),
  AiToolSpec(
    name: 'trash_items',
    description: 'Dosya veya klasörleri çöp kutusuna gönderir.',
    parameters: {
      'type': 'object',
      'properties': {
        'paths': {
          'type': 'array',
          'items': {'type': 'string'},
        },
      },
      'required': ['paths'],
    },
  ),
];

const _system = AiMessage.system(
  'Sen Fir File Manager dosya yöneticisinin asistanısın. Kullanıcının '
  'isteğini uygun araçla yerine getir. Her istekte tam olarak bir araç çağır.',
);

void main() {
  final model = Platform.environment['FIR_AI_MODEL'];

  test(
    'the local model picks a tool and reuses the cached tool definitions',
    () async {
      final service = LocalModelService(
        config: () => defaultLocalModelConfig(),
      );
      addTearDown(service.stop);

      final first = await service.chat(const [
        _system,
        AiMessage.user('Bilgisayara VLC kur'),
      ], tools: _tools);
      final second = await service.chat(const [
        _system,
        AiMessage.user('Çöpe at: eski_fatura_2019.xlsx'),
      ], tools: _tools);

      expect(first.toolCalls.single.name, 'install_program');
      expect(first.toolCalls.single.arguments['name'], 'VLC');
      expect(second.toolCalls.single.name, 'trash_items');
      expect(second.cachedPromptTokens, greaterThan(0));
      // ignore: avoid_print
      print(
        'LIVE: prompt=${second.promptTokens} '
        'cached=${second.cachedPromptTokens}',
      );
    },
    skip: model == null
        ? 'FIR_AI_MODEL is not set; the live model test is opt-in'
        : false,
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
