import 'dart:io';

import 'package:flutter/foundation.dart';

/// A service the user added by its address. Its key is not part of it, so
/// this may be stored and shown.
@immutable
class CustomService {
  const CustomService({
    required this.id,
    required this.name,
    required this.address,
    required this.model,
    this.canUseTools,
    this.refusedFields = const {},
  });

  final String id;
  final String name;

  /// What `/models` and `/chat/completions` are added to.
  final Uri address;
  final String model;

  /// What the last trial found; null when it was not tried.
  final bool? canUseTools;

  /// Optional request fields the service does not accept.
  final Set<String> refusedFields;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'address': '$address',
    'model': model,
    if (canUseTools != null) 'canUseTools': canUseTools,
    if (refusedFields.isNotEmpty) 'refusedFields': refusedFields.toList(),
  };

  /// Null when [json] is not a service this app may ask.
  static CustomService? fromJson(Object? json) {
    if (json case {
      'id': final String id,
      'name': final String name,
      'address': final String text,
      'model': final String model,
    }) {
      final address = ServiceAddress.parse(text).uri;
      if (address == null) return null;
      final refused = json['refusedFields'];
      return CustomService(
        id: id,
        name: name,
        address: address,
        model: model,
        canUseTools: json['canUseTools'] as bool?,
        refusedFields: {if (refused is List) ...refused.whereType<String>()},
      );
    }
    return null;
  }
}

/// Claude has an interface of its own; every other service speaks the OpenAI
/// format.
bool speaksClaude(Uri address) => address.host == 'api.anthropic.com';

enum AddressProblem {
  /// Not an http or https address.
  invalid,

  /// A name, password or key is written into the address.
  containsSecret,

  /// Plain http to a computer on the internet.
  notEncrypted,
}

/// What the user typed as an address, corrected or refused.
class ServiceAddress {
  const ServiceAddress._(this.uri, this.problem);

  final Uri? uri;
  final AddressProblem? problem;

  static ServiceAddress parse(String text) {
    const invalid = ServiceAddress._(null, AddressProblem.invalid);
    var typed = text.trim();
    if (typed.isEmpty || typed.contains(RegExp(r'\s'))) return invalid;
    if (!typed.contains('://')) typed = 'https://$typed';
    final uri = Uri.tryParse(typed);
    if (uri == null || uri.host.isEmpty) return invalid;
    if (uri.scheme != 'https' && uri.scheme != 'http') return invalid;
    if (uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment) {
      return const ServiceAddress._(null, AddressProblem.containsSecret);
    }
    if (uri.scheme == 'http' && !isOnLocalNetwork(uri)) {
      return const ServiceAddress._(null, AddressProblem.notEncrypted);
    }
    final path = [...uri.pathSegments.where((part) => part.isNotEmpty)];
    // People copy the whole address of a request.
    if (path.length >= 2 &&
        path.last == 'completions' &&
        path[path.length - 2] == 'chat') {
      path.length -= 2;
    } else if (path.isNotEmpty && path.last == 'models') {
      path.length -= 1;
    }
    return ServiceAddress._(
      Uri(
        scheme: uri.scheme,
        host: uri.host,
        port: uri.hasPort ? uri.port : null,
        pathSegments: path,
      ),
      null,
    );
  }
}

bool isOnThisComputer(Uri uri) =>
    uri.host == 'localhost' ||
    (InternetAddress.tryParse(uri.host)?.isLoopback ?? false);

bool isOnLocalNetwork(Uri uri) {
  if (isOnThisComputer(uri)) return true;
  final address = InternetAddress.tryParse(uri.host);
  if (address == null) {
    return !uri.host.contains('.') || uri.host.endsWith('.local');
  }
  if (address.isLinkLocal) return true;
  final bytes = address.rawAddress;
  if (bytes.length == 16) return bytes[0] & 0xfe == 0xfc;
  return bytes[0] == 10 ||
      (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] < 32) ||
      (bytes[0] == 192 && bytes[1] == 168);
}

/// A key only travels encrypted, or inside this computer.
bool mayReceiveKey(Uri uri) => uri.scheme == 'https' || isOnThisComputer(uri);

/// Whether [key] can be sent in a header at all; a pasted line break or a
/// Turkish letter cannot.
bool isUsableKey(String key) => RegExp(r'^[\x21-\x7E]+$').hasMatch(key);

/// Fills the form with a service's name and address. Each address is the one
/// in the service's own documentation; EVREN's came from the user and
/// answers.
enum ServiceTemplate {
  claude(
    'Claude',
    'https://api.anthropic.com/v1',
    'https://platform.claude.com',
    model: 'claude-opus-5-5',
  ),
  evren('EVREN (SSB)', 'https://evren-llmapi.ssyz.org.tr/v1', null),
  openRouter(
    'OpenRouter',
    'https://openrouter.ai/api/v1',
    'https://openrouter.ai/settings/keys',
  ),
  groq(
    'Groq',
    'https://api.groq.com/openai/v1',
    'https://console.groq.com/keys',
  ),
  gemini(
    'Google Gemini',
    'https://generativelanguage.googleapis.com/v1beta/openai',
    'https://aistudio.google.com/apikey',
  ),
  openAi(
    'OpenAI',
    'https://api.openai.com/v1',
    'https://platform.openai.com/api-keys',
  );

  const ServiceTemplate(this.label, this.address, this.keyPage, {this.model});

  final String label;
  final String address;

  /// Where the user makes a key; null when no page was confirmed.
  final String? keyPage;

  /// What to start with; the user can pick another one.
  final String? model;
}
