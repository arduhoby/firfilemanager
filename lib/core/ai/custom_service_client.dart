import 'ai_exception.dart';
import 'ai_http.dart';
import 'ai_models.dart';
import 'custom_service.dart';
import 'openai_backend.dart';

/// A model a service offers.
class OfferedModel {
  const OfferedModel({required this.id, this.isFree});

  final String id;

  /// Null when the service says nothing about prices.
  final bool? isFree;
}

/// What a trial found out about a model.
class ServiceTrial {
  const ServiceTrial({required this.canUseTools, required this.refusedFields});

  final bool canUseTools;
  final Set<String> refusedFields;
}

/// Looks at a service before the assistant uses it: which models it has and
/// whether one of them answers and calls tools. Nothing about this computer
/// is sent.
class CustomServiceClient {
  CustomServiceClient({
    required this.address,
    String? key,
    this.timeout = const Duration(seconds: 60),
  }) : _authorization = key == null ? null : 'Bearer $key' {
    if (key != null && (!mayReceiveKey(address) || !isUsableKey(key))) {
      throw ArgumentError('the key cannot be sent to this address');
    }
    _http = AiHttp(authorization: _authorization);
  }

  final Uri address;
  final Duration timeout;
  final String? _authorization;
  late final AiHttp _http;
  OpenAiBackend? _asking;
  var _closed = false;

  /// The service's models; null when it has no list to give.
  Future<List<OfferedModel>?> models() async {
    final Map<String, Object?> json;
    try {
      json = await _http.json(
        address.replace(pathSegments: [...address.pathSegments, 'models']),
        timeout: timeout,
      );
    } on AiHttpException catch (error) {
      if (const {404, 405, 501}.contains(error.status)) return null;
      throw explainServiceError(error);
    }
    final data = json['data'];
    if (data is! List) return null;
    final found = {
      for (final raw in data)
        if (raw case {'id': final String id})
          id: OfferedModel(id: id, isFree: _isFree(raw['pricing'])),
    };
    return [...found.values]..sort((a, b) => a.id.compareTo(b.id));
  }

  static bool? _isFree(Object? pricing) {
    if (pricing is! Map || pricing.isEmpty) return null;
    final prices = [
      for (final price in pricing.values)
        if (price is num || price is String) num.tryParse('$price'),
    ];
    if (prices.isEmpty || prices.contains(null)) return null;
    return prices.every((price) => price == 0);
  }

  static const _probe = AiToolSpec(
    name: 'report_number',
    description: 'Reports a number. It changes nothing.',
    parameters: {
      'type': 'object',
      'properties': {
        'number': {'type': 'integer'},
      },
      'required': ['number'],
    },
  );

  /// Asks [model] to call a harmless tool. This spends a few hundred tokens.
  Future<ServiceTrial> tryModel(String model) async {
    final refused = <String>{};
    var tools = const [_probe];
    while (true) {
      if (_closed) {
        throw const AiException(AiErrorCode.cancelled, 'trial was closed');
      }
      final asking = _asking = OpenAiBackend(
        baseUri: address,
        model: model,
        authorization: _authorization,
        timeout: timeout,
        refusedFields: {...refused},
      );
      try {
        final reply = await asking.chat(const [
          AiMessage.user('Call the tool report_number with the number 7.'),
        ], tools: tools);
        return ServiceTrial(
          canUseTools: reply.toolCalls.any((call) => call.name == _probe.name),
          refusedFields: refused,
        );
      } on AiHttpException catch (error) {
        final field = _refusedField(error, refused);
        if (field != null) {
          refused.add(field);
        } else if (tools.isNotEmpty && _refusesTools(error)) {
          tools = const [];
        } else {
          throw explainServiceError(error);
        }
      } finally {
        asking.close();
        _asking = null;
      }
    }
  }

  static bool _isRefusal(AiHttpException error) =>
      error.status == 400 || error.status == 422;

  static String? _refusedField(AiHttpException error, Set<String> known) =>
      _isRefusal(error)
      ? OpenAiBackend.optionalFields
            .where((f) => !known.contains(f) && error.body.contains(f))
            .firstOrNull
      : null;

  static bool _refusesTools(AiHttpException error) =>
      (_isRefusal(error) || error.status == 404) &&
      error.body.toLowerCase().contains('tool');

  void close() {
    _closed = true;
    _http
      ..cancel()
      ..close();
    _asking?.cancel();
  }
}

/// Tells apart the errors a user can do something about.
AiException explainServiceError(AiHttpException error) =>
    switch (error.status) {
      401 || 403 => AiException(AiErrorCode.keyRejected, error.message),
      402 => AiException(AiErrorCode.outOfCredit, error.message),
      404 => AiException(AiErrorCode.modelRemoved, error.message),
      429 => AiException(
        AiErrorCode.rateLimited,
        error.message,
        retryAfter: error.retryAfter,
      ),
      _ => error,
    };
