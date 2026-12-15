import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Seals credentials before they are written to the SQLite database.
///
/// The key comes from the platform keychain (see [CredentialKeyStore]), never
/// from a file next to the data, so a stolen database alone is not enough to
/// recover a password. Passwords and OAuth secrets must never be written in
/// clear text anywhere (AGENTS.md §4).
///
/// The construction is a keystream cipher built from HMAC-SHA256, which the
/// project already depends on through `package:crypto`, plus an HMAC tag over
/// the nonce and the ciphertext. It is authenticated, so a tampered row is
/// rejected instead of returning garbage as a password.
class CredentialCipher {
  CredentialCipher(this.key) {
    if (key.length < 32) {
      throw ArgumentError.value(
        key.length,
        'key',
        'A credential key must be at least 32 bytes.',
      );
    }
  }

  /// Builds a cipher from the base64 key stored in the platform keychain.
  factory CredentialCipher.fromBase64(String encodedKey) =>
      CredentialCipher(base64Decode(encodedKey));

  /// A fresh 32-byte key, base64 encoded for storage in the keychain.
  static String generateKeyBase64([Random? random]) {
    final source = random ?? Random.secure();
    final bytes = Uint8List.fromList(
      List<int>.generate(32, (_) => source.nextInt(256)),
    );
    return base64Encode(bytes);
  }

  static const int _nonceLength = 16;
  static const int _tagLength = 32;
  static const String _versionPrefix = 'v1:';

  final Uint8List key;

  /// Encrypts [plainText]. The result is `v1:` followed by base64 of
  /// `nonce || ciphertext || tag`.
  String seal(String plainText, {Random? random}) {
    final nonce = Uint8List.fromList(
      List<int>.generate(
        _nonceLength,
        (_) => (random ?? Random.secure()).nextInt(256),
      ),
    );
    final data = Uint8List.fromList(utf8.encode(plainText));
    final cipher = _keystream(nonce, data.length);
    final encrypted = Uint8List(data.length);
    for (var i = 0; i < data.length; i++) {
      encrypted[i] = data[i] ^ cipher[i];
    }
    final tag = _tag(nonce, encrypted);
    return '$_versionPrefix${base64Encode([...nonce, ...encrypted, ...tag])}';
  }

  /// Reverses [seal]. Throws [FormatException] when the payload is malformed
  /// or has been tampered with, so a corrupt row is reported instead of
  /// decoded into a wrong password.
  String open(String sealed) {
    if (!sealed.startsWith(_versionPrefix)) {
      throw const FormatException('Unknown credential payload version.');
    }
    final payload = base64Decode(sealed.substring(_versionPrefix.length));
    if (payload.length < _nonceLength + _tagLength) {
      throw const FormatException('Credential payload is too short.');
    }
    final nonce = payload.sublist(0, _nonceLength);
    final encrypted = payload.sublist(
      _nonceLength,
      payload.length - _tagLength,
    );
    final tag = payload.sublist(payload.length - _tagLength);
    final expected = _tag(nonce, encrypted);
    if (!_constantTimeEquals(tag, expected)) {
      throw const FormatException(
        'Credential payload failed its integrity check.',
      );
    }
    final cipher = _keystream(nonce, encrypted.length);
    final data = Uint8List(encrypted.length);
    for (var i = 0; i < encrypted.length; i++) {
      data[i] = encrypted[i] ^ cipher[i];
    }
    return utf8.decode(data);
  }

  /// HMAC-SHA256 in counter mode, one 32-byte block per request.
  Uint8List _keystream(Uint8List nonce, int length) {
    final out = Uint8List(length);
    var offset = 0;
    var counter = 0;
    while (offset < length) {
      final block = Hmac(sha256, key)
          .convert([...nonce, ..._counterBytes(counter)])
          .bytes;
      final take = min(block.length, length - offset);
      out.setRange(offset, offset + take, block);
      offset += take;
      counter++;
    }
    return out;
  }

  Uint8List _tag(Uint8List nonce, Uint8List encrypted) {
    return Uint8List.fromList(
      Hmac(sha256, key).convert([...nonce, ...encrypted]).bytes,
    );
  }

  Uint8List _counterBytes(int counter) {
    final bytes = Uint8List(8);
    ByteData.view(bytes.buffer).setUint64(0, counter, Endian.big);
    return bytes;
  }

  bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
