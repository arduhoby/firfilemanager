// Disconnecting swallowed a failing close without a trace (AGENTS.md: no
// silent catch). Disconnect still completes, but the failure is logged.
import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/core/storage/providers/smb_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:smb_connect/smb_connect.dart';

class _MockSmbConnect extends Mock implements SmbConnect {}

void main() {
  test('a failing close is logged and disconnect still completes', () async {
    final client = _MockSmbConnect();
    when(() => client.close()).thenThrow(StateError('socket already closed'));
    final provider = SmbProvider.withClient(
      profile: ConnectionProfile(type: ConnectionType.smb, name: 'Test SMB'),
      password: null,
      client: client,
    );
    final lines = <String>[];
    final savedDebugPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) => lines.add(message ?? '');
    addTearDown(() => debugPrint = savedDebugPrint);

    await provider.disconnect();

    expect(provider.isConnected, isFalse);
    expect(
      lines.where((line) => line.startsWith('SMB DISCONNECT FAILED')),
      hasLength(1),
    );
  });
}
