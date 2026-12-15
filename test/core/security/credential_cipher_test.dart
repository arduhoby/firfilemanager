import 'dart:math';
import 'dart:typed_data';

import 'package:fir_file_manager/core/security/credential_cipher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final key = CredentialCipher.generateKeyBase64(Random(7));

  group('CredentialCipher', () {
    test('round-trips a password unchanged', () {
      final cipher = CredentialCipher.fromBase64(key);
      const password = 'p@ssw0rd-üçğışç-🔐';
      expect(cipher.open(cipher.seal(password)), password);
    });

    test('seals the same value differently every time (random nonce)', () {
      final cipher = CredentialCipher.fromBase64(key);
      expect(cipher.seal('same'), isNot(cipher.seal('same')));
    });

    test('never writes the password in clear text', () {
      final cipher = CredentialCipher.fromBase64(key);
      const password = 'very-secret-password';
      expect(cipher.seal(password), isNot(contains(password)));
    });

    test('rejects a tampered payload instead of returning garbage', () {
      final cipher = CredentialCipher.fromBase64(key);
      final sealed = cipher.seal('secret');
      // Flip one base64 character in the ciphertext area.
      final chars = sealed.split('');
      final index = sealed.length - 10;
      chars[index] = chars[index] == 'A' ? 'B' : 'A';
      expect(
        () => cipher.open(chars.join()),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects a payload sealed with another key', () {
      final other = CredentialCipher.fromBase64(
        CredentialCipher.generateKeyBase64(Random(9)),
      );
      final sealed = other.seal('secret');
      expect(
        () => CredentialCipher.fromBase64(key).open(sealed),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects an unknown payload version', () {
      final cipher = CredentialCipher.fromBase64(key);
      expect(
        () => cipher.open('v9:AAAA'),
        throwsA(isA<FormatException>()),
      );
    });

    test('handles an empty value', () {
      final cipher = CredentialCipher.fromBase64(key);
      expect(cipher.open(cipher.seal('')), '');
    });

    test('handles a long private key', () {
      final cipher = CredentialCipher.fromBase64(key);
      final privateKey = List.generate(
        80,
        (i) => '-----BEGIN KEY ${i}-----payload$i',
      ).join('\n');
      expect(cipher.open(cipher.seal(privateKey)), privateKey);
    });

    test('rejects a key shorter than 32 bytes', () {
      expect(
        () => CredentialCipher(Uint8List(16)),
        throwsA(isA<ArgumentError>()),
      );
    });
  });
}
