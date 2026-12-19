import 'package:fir_file_manager/core/ai/custom_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('an address is corrected to what the paths are added to', () {
    for (final (typed, used) in [
      ('https://api.x.com/v1', 'https://api.x.com/v1'),
      (' https://api.x.com/v1/ ', 'https://api.x.com/v1'),
      ('api.x.com/v1', 'https://api.x.com/v1'),
      ('https://api.x.com/v1/chat/completions', 'https://api.x.com/v1'),
      ('https://api.x.com/v1/models/', 'https://api.x.com/v1'),
      ('https://x.com/v1beta/openai/', 'https://x.com/v1beta/openai'),
      ('http://localhost:8080/v1', 'http://localhost:8080/v1'),
      ('http://192.168.2.5:1234/v1', 'http://192.168.2.5:1234/v1'),
    ]) {
      expect('${ServiceAddress.parse(typed).uri}', used, reason: typed);
    }
  });

  test('an address that is wrong, leaks or is not encrypted is refused', () {
    for (final (typed, problem) in [
      ('', AddressProblem.invalid),
      ('ftp://x.com', AddressProblem.invalid),
      ('https://x .com', AddressProblem.invalid),
      ('https://me:secret@x.com/v1', AddressProblem.containsSecret),
      ('https://x.com/v1?key=secret', AddressProblem.containsSecret),
      ('https://x.com/v1#secret', AddressProblem.containsSecret),
      ('http://x.com/v1', AddressProblem.notEncrypted),
      ('http://172.32.0.1/v1', AddressProblem.notEncrypted),
      ('http://8.8.8.8/v1', AddressProblem.notEncrypted),
    ]) {
      final address = ServiceAddress.parse(typed);
      expect((address.uri, address.problem), (null, problem), reason: typed);
    }
  });

  test('a key goes over https or stays on this computer', () {
    for (final (address, may) in [
      ('https://x.com/v1', true),
      ('http://127.0.0.1:1234/v1', true),
      ('http://localhost/v1', true),
      ('http://192.168.2.5/v1', false),
      ('http://server/v1', false),
    ]) {
      expect(mayReceiveKey(Uri.parse(address)), may, reason: address);
    }
    expect(isUsableKey('sk-abc_123'), isTrue);
    for (final key in ['', 'a b', 'a\nb', 'anahtarı']) {
      expect(isUsableKey(key), isFalse, reason: key);
    }
  });

  test('every template has an address this app accepts', () {
    for (final template in ServiceTemplate.values) {
      expect('${ServiceAddress.parse(template.address).uri}', template.address);
    }
  });
}
