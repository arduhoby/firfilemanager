import '../../core/storage/models/connection_profile.dart';

/// A connection the model described, before the user sees it in the
/// connection form. It never carries a password.
sealed class ParsedConnection {
  const ParsedConnection();
}

class ValidConnection extends ParsedConnection {
  const ValidConnection(this.draft);

  final ConnectionProfile draft;
}

enum ConnectionProblem {
  /// The type is missing or not one the app knows.
  unknownType,

  /// A server type without a usable address.
  missingAddress,

  /// The port is not a number from 1 to 65535.
  invalidPort,
}

class InvalidConnection extends ParsedConnection {
  const InvalidConnection(this.problem, [this.detail = '']);

  final ConnectionProblem problem;
  final String detail;
}

String _fold(String text) => text
    .toLowerCase()
    .replaceAll('ı', 'i')
    .replaceAll('ş', 's')
    .replaceAll('ğ', 'g')
    .replaceAll('ü', 'u')
    .replaceAll('ö', 'o')
    .replaceAll('ç', 'c')
    .replaceAll(RegExp('[^a-z0-9]'), '');

ConnectionType? _typeFromWord(String word) => switch (_fold(word)) {
  'sftp' || 'ssh' || 'scp' => ConnectionType.sftp,
  'ftp' => ConnectionType.ftp,
  'ftps' || 'ftpes' => ConnectionType.ftps,
  'webdav' || 'dav' || 'davs' || 'http' || 'https' => ConnectionType.webdav,
  'smb' ||
  'samba' ||
  'cifs' ||
  'windowspaylasimi' ||
  'agpaylasimi' ||
  'windowsshare' ||
  'networkshare' => ConnectionType.smb,
  'nextcloud' || 'owncloud' => ConnectionType.nextcloud,
  'gdrive' || 'googledrive' || 'drive' => ConnectionType.gdrive,
  'onedrive' => ConnectionType.onedrive,
  'dropbox' => ConnectionType.dropbox,
  _ => null,
};

bool _isCloud(ConnectionType type) => switch (type) {
  ConnectionType.gdrive ||
  ConnectionType.onedrive ||
  ConnectionType.dropbox => true,
  _ => false,
};

/// Reads `prepare_connection`'s arguments: type, address (a host, an IP or a
/// URL such as smb://nas/belgeler or https://bulut.ornek.com/remote.php/dav),
/// port, username, path and name. A password in the address is dropped.
ParsedConnection parseAssistantConnection(Map<String, Object?> arguments) {
  String? text(String key) {
    final value = arguments[key];
    if (value is String && value.trim().isNotEmpty) return value.trim();
    if (value is num) return '$value';
    return null;
  }

  var address = text('address') ?? text('host') ?? '';
  String? scheme;
  final schemeMatch = RegExp(
    r'^([a-zA-Z][a-zA-Z0-9+.-]*)://',
  ).firstMatch(address);
  if (schemeMatch != null) {
    scheme = schemeMatch.group(1);
    address = address.substring(schemeMatch.end);
  }
  // Windows style \\server\share.
  if (address.startsWith(r'\\')) {
    scheme ??= 'smb';
    address = address.substring(2).replaceAll(r'\', '/');
  }

  final typeText = text('type');
  final type =
      (typeText == null ? null : _typeFromWord(typeText)) ??
      (scheme == null ? null : _typeFromWord(scheme));
  if (type == null || type == ConnectionType.local) {
    return InvalidConnection(ConnectionProblem.unknownType, typeText ?? '');
  }
  if (_isCloud(type)) {
    return ValidConnection(
      ConnectionProfile(
        type: type,
        name: text('name') ?? _cloudName(type),
        authMethod: AuthMethod.oauth2,
      ),
    );
  }

  String? pathFromAddress;
  final slash = address.indexOf('/');
  if (slash >= 0) {
    pathFromAddress = address.substring(slash);
    address = address.substring(0, slash);
  }
  String? userFromAddress;
  final at = address.lastIndexOf('@');
  if (at >= 0) {
    // user:password@host keeps only the user.
    userFromAddress = address.substring(0, at).split(':').first;
    address = address.substring(at + 1);
  }
  int? portFromAddress;
  final colon = address.lastIndexOf(':');
  if (colon >= 0 && !address.contains(']')) {
    portFromAddress = int.tryParse(address.substring(colon + 1));
    address = address.substring(0, colon);
  }
  final host = address.trim();
  if (host.isEmpty || host.contains(' ')) {
    return InvalidConnection(ConnectionProblem.missingAddress, host);
  }

  final portText = text('port');
  int? port = portFromAddress;
  if (portText != null) {
    port = int.tryParse(portText);
    if (port == null) {
      return InvalidConnection(ConnectionProblem.invalidPort, portText);
    }
  }
  if (port != null && (port < 1 || port > 65535)) {
    return InvalidConnection(ConnectionProblem.invalidPort, '$port');
  }
  // http:// without a port is port 80; https:// keeps the default 443.
  if (port == null &&
      type == ConnectionType.webdav &&
      scheme?.toLowerCase() == 'http') {
    port = 80;
  }

  var path = text('path') ?? pathFromAddress ?? '/';
  if (!path.startsWith('/')) path = '/$path';
  final username = text('username') ?? text('user') ?? userFromAddress;
  return ValidConnection(
    ConnectionProfile(
      type: type,
      name: text('name') ?? host,
      host: host,
      port: port,
      username: username,
      defaultPath: path,
    ),
  );
}

String _cloudName(ConnectionType type) => switch (type) {
  ConnectionType.gdrive => 'Google Drive',
  ConnectionType.onedrive => 'OneDrive',
  _ => 'Dropbox',
};

/// The saved connection this draft would repeat: same type, address and
/// user, or for a cloud drive the same kind of drive.
ConnectionProfile? sameConnection(
  ConnectionProfile draft,
  List<ConnectionProfile> saved,
) {
  for (final profile in saved) {
    if (profile.type != draft.type) continue;
    if (_isCloud(draft.type)) return profile;
    if (profile.host?.toLowerCase() == draft.host?.toLowerCase() &&
        profile.effectivePort == draft.effectivePort &&
        (profile.username ?? '').toLowerCase() ==
            (draft.username ?? '').toLowerCase()) {
      return profile;
    }
  }
  return null;
}
