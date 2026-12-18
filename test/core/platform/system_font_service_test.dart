import 'package:fir_file_manager/core/platform/system_font_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('fc-list output: first name per line, unique and sorted', () {
    const output =
        'DejaVu Sans,DejaVu Sans Light\n'
        'Noto Sans\n'
        'DejaVu Sans\n'
        '\n'
        'Cantarell\n';
    expect(SystemFontService.parseFcList(output), [
      'Cantarell',
      'DejaVu Sans',
      'Noto Sans',
    ]);
  });

  test('PowerShell output: one family per line, blanks and CR dropped', () {
    const output = 'Arial\r\nSegoe UI\r\n\r\nArial\r\nCambria Math\r\n';
    expect(SystemFontService.parseLines(output), [
      'Arial',
      'Cambria Math',
      'Segoe UI',
    ]);
  });

  test('hidden system families (leading dot) are not offered', () {
    expect(SystemFontService.clean(['.AppleSystemUIFont', 'Menlo', 'menlo']), [
      'Menlo',
    ]);
  });

  test('macOS families come from the native channel', () async {
    const channel = MethodChannel('test/fonts');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'families');
          return ['Menlo', '.SFNS', 'Avenir'];
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    final service = SystemFontService(
      platform: FontPlatform.macos,
      channel: channel,
    );
    expect(await service.families(), ['Avenir', 'Menlo']);
  });

  test('a failing font lookup yields an empty list, not a crash', () async {
    const channel = MethodChannel('test/fonts-broken');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          throw PlatformException(code: 'boom');
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    final service = SystemFontService(
      platform: FontPlatform.macos,
      channel: channel,
    );
    expect(await service.families(), isEmpty);
  });

  test('platforms without a lookup return an empty list', () async {
    final service = SystemFontService(platform: FontPlatform.other);
    expect(await service.families(), isEmpty);
  });
}
