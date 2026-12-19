import 'package:fir_file_manager/core/ai/ai_exception.dart';
import 'package:fir_file_manager/core/ai/custom_service.dart';
import 'package:fir_file_manager/core/ai/custom_service_client.dart';
import 'package:fir_file_manager/core/ai/custom_service_store.dart';
import 'package:fir_file_manager/features/settings/custom_service_dialog.dart';
import 'package:fir_file_manager/features/settings/custom_services_section.dart';
import 'package:fir_file_manager/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Services extends CustomServices {
  _Services(this._start);
  final List<CustomService> _start;
  final savedKeys = <String?>[];

  @override
  Future<List<CustomService>> build() async => _start;

  @override
  Future<bool> save(CustomService service, {String? key}) async {
    savedKeys.add(key);
    state = AsyncData([
      ...state.value!.where((s) => s.id != service.id),
      service,
    ]);
    return true;
  }

  @override
  Future<String?> keyFor(CustomService service) async =>
      service.address.host == 'api.x.com' ? 'saved-key' : null;

  @override
  Future<void> remove(String id) async =>
      state = AsyncData([...state.value!.where((s) => s.id != id)]);
}

class _Client implements CustomServiceClient {
  _Client(this.address);
  @override
  final Uri address;
  @override
  Duration get timeout => Duration.zero;

  static List<OfferedModel>? offered;
  static Object trial = const ServiceTrial(
    canUseTools: true,
    refusedFields: {'temperature'},
  );

  @override
  Future<List<OfferedModel>?> models() async => offered;

  @override
  Future<ServiceTrial> tryModel(String model) async =>
      trial is ServiceTrial ? trial as ServiceTrial : throw trial;

  @override
  void close() {}
}

void main() {
  final asked = <(Uri, String?)>[];
  late _Services services;

  Future<void> show(
    WidgetTester tester, [
    List<CustomService> start = const [],
  ]) async {
    asked.clear();
    services = _Services(start);
    _Client.offered = const [
      OfferedModel(id: 'free-model', isFree: true),
      OfferedModel(id: 'paid-model', isFree: false),
    ];
    _Client.trial = const ServiceTrial(
      canUseTools: true,
      refusedFields: {'temperature'},
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          customServicesProvider.overrideWith(() => services),
          customServiceClientProvider.overrideWithValue((address, key) {
            asked.add((address, key));
            return _Client(address);
          }),
        ],
        child: const MaterialApp(
          locale: Locale('tr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: CustomServicesSection()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder at(String name) => find.byKey(ValueKey('service-$name'));
  Future<void> type(WidgetTester tester, String field, String text) async {
    await tester.enterText(at(field), text);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  bool enabled(WidgetTester tester, String name) =>
      tester.widget<ButtonStyleButton>(at(name)).enabled;

  testWidgets('a template, a listed model and a trial make a service', (
    tester,
  ) async {
    await show(tester);
    await tap(tester, find.text('Hizmet ekle'));
    expect(enabled(tester, 'save'), isFalse);

    await tap(tester, at('template'));
    await tap(tester, find.text('OpenRouter').last);
    await type(tester, 'key', 'my-key');
    await tap(tester, at('models'));
    expect(find.text('2 model bulundu.'), findsOneWidget);

    await tap(tester, find.text('Yalnızca ücretsiz'));
    await tap(tester, at('model'));
    await type(tester, 'model', 'model');
    expect(find.text('paid-model'), findsNothing);
    await tap(tester, find.text('free-model'));

    await tap(tester, at('try'));
    expect(find.text('Çalışıyor. Model araç çağırabiliyor.'), findsOneWidget);
    await tap(tester, at('save'));

    final address = Uri.parse('https://openrouter.ai/api/v1');
    expect(asked, [(address, 'my-key'), (address, 'my-key')]);
    expect(services.savedKeys, ['my-key']);
    final saved = services.state.value!.single;
    expect(
      (saved.name, saved.address, saved.model, saved.canUseTools),
      ('OpenRouter', address, 'free-model', true),
    );
    expect(saved.refusedFields, {'temperature'});
    expect(find.text('OpenRouter · free-model'), findsOneWidget);
    expect(find.text('openrouter.ai · araç çağırabiliyor'), findsOneWidget);
  });

  testWidgets('Claude comes with its address and a model to start with', (
    tester,
  ) async {
    await show(tester);
    await tap(tester, find.text('Hizmet ekle'));
    await tap(tester, at('template'));
    await tap(tester, find.text('Claude').last);
    await type(tester, 'key', 'my-key');
    await tap(tester, at('save'));

    final saved = services.state.value!.single;
    expect(
      (saved.name, '${saved.address}', saved.model),
      ('Claude', 'https://api.anthropic.com/v1', 'claude-opus-5-5'),
    );
  });

  testWidgets('a key is hidden, and not sent without encryption', (
    tester,
  ) async {
    await show(tester);
    await tap(tester, find.text('Hizmet ekle'));
    await type(tester, 'name', 'Ev');
    await type(tester, 'address', 'http://192.168.2.5:1234/v1');
    await type(tester, 'model', 'm');
    expect(enabled(tester, 'save'), isTrue);

    await type(tester, 'key', 'my-key');
    expect(tester.widget<TextField>(at('key')).obscureText, isTrue);
    expect(
      find.textContaining('Anahtar şifresiz adrese gönderilmez'),
      findsOneWidget,
    );
    for (final button in ['models', 'try', 'save']) {
      expect(enabled(tester, button), isFalse, reason: button);
    }
  });

  testWidgets('a saved key is used only for its own server', (tester) async {
    final service = CustomService(
      id: 'a',
      name: 'X',
      address: Uri.parse('https://api.x.com/v1'),
      model: 'm',
      canUseTools: true,
    );
    await show(tester, [service]);
    await tap(tester, find.byTooltip('Hizmeti düzenle'));
    await tap(tester, at('try'));
    await type(tester, 'address', 'https://other.com/v1');
    await tap(tester, at('models'));
    expect([for (final (_, key) in asked) key], ['saved-key', null]);

    // The trial was of the old address, so it says nothing about this one.
    await tap(tester, at('save'));
    expect(services.savedKeys, [null]);
    expect(services.state.value!.single.canUseTools, isNull);
  });

  testWidgets('what went wrong is told, and the form stays', (tester) async {
    await show(tester);
    await tap(tester, find.text('Hizmet ekle'));
    await type(tester, 'address', 'https://x.com/v1');
    await type(tester, 'model', 'm');

    _Client.offered = null;
    await tap(tester, at('models'));
    expect(find.textContaining('Model adını elle yaz'), findsOneWidget);
    for (final (error, text) in [
      (
        const AiException(AiErrorCode.keyRejected, ''),
        'Hizmet anahtarı kabul etmedi',
      ),
      (const AiException(AiErrorCode.outOfCredit, ''), 'kredin bitmiş'),
      (
        const AiException(
          AiErrorCode.rateLimited,
          '',
          retryAfter: Duration(seconds: 30),
        ),
        '30 saniye sonra',
      ),
    ]) {
      _Client.trial = error;
      await tap(tester, at('try'));
      expect(find.textContaining(text), findsOneWidget);
    }
  });

  testWidgets('a service is deleted only after asking', (tester) async {
    await show(tester, [
      CustomService(
        id: 'a',
        name: 'X',
        address: Uri.parse('https://api.x.com/v1'),
        model: 'm',
      ),
    ]);
    await tap(tester, find.byTooltip('Hizmeti sil'));
    await tap(tester, find.byType(TextButton).last);
    expect(services.state.value, hasLength(1));

    await tap(tester, find.byTooltip('Hizmeti sil'));
    await tap(tester, find.byType(FilledButton));
    expect(services.state.value, isEmpty);
  });
}
