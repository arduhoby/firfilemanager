import 'dart:io';

import 'package:fir_file_manager/core/persistence/app_preferences.dart';
import 'package:fir_file_manager/features/server_mode/server_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<int> _freePort() async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  return port;
}

Future<void> _testBody(Future<void> Function(ServerState notifier) fn) async {
  SharedPreferences.setMockInitialValues({});
  AppPreferences.resetForTesting();
  final container = ProviderContainer();
  addTearDown(container.dispose);
  final notifier = container.read(serverStateProvider.notifier);
  await notifier.configLoaded;
  await fn(notifier);
}

void main() {
  test('startFtp twice concurrently runs a single server', () async {
    final folder = Directory.systemTemp.createTempSync('ffm_srv_');
    addTearDown(() {
      try {
        folder.deleteSync(recursive: true);
      } catch (_) {}
    });

    await _testBody((notifier) async {
      notifier.updateConfig(
        sharedFolder: folder.path,
        ftpPort: await _freePort(),
      );
      await notifier.lastPersist;

      await Future.wait([notifier.startFtp(), notifier.startFtp()]);

      final logs = notifier.state.logs;
      expect(notifier.state.isFtpRunning, isTrue);
      expect(logs.where((l) => l.contains('successfully started')).length, 1);
      expect(logs.any((l) => l.contains('Failed to start')), isFalse);

      await notifier.stopFtp();
      expect(notifier.state.isFtpRunning, isFalse);
      expect(notifier.state.activeConnections, isEmpty);
    });
  });

  test('startWebDav twice concurrently runs a single server', () async {
    final folder = Directory.systemTemp.createTempSync('ffm_srv_');
    addTearDown(() {
      try {
        folder.deleteSync(recursive: true);
      } catch (_) {}
    });

    await _testBody((notifier) async {
      notifier.updateConfig(
        sharedFolder: folder.path,
        webDavPort: await _freePort(),
      );
      await notifier.lastPersist;

      await Future.wait([notifier.startWebDav(), notifier.startWebDav()]);

      final logs = notifier.state.logs;
      expect(notifier.state.isWebDavRunning, isTrue);
      expect(logs.where((l) => l.contains('successfully started')).length, 1);
      expect(logs.any((l) => l.contains('Failed to start')), isFalse);

      await notifier.stopWebDav();
      expect(notifier.state.isWebDavRunning, isFalse);
    });
  });

  test('startFtp without a shared folder fails without running', () async {
    await _testBody((notifier) async {
      notifier.updateConfig(sharedFolder: '');
      await notifier.lastPersist;

      await notifier.startFtp();
      expect(notifier.state.isFtpRunning, isFalse);
      expect(
        notifier.state.logs.any((l) => l.contains('Shared folder is not set')),
        isTrue,
      );
    });
  });

  test('config persists across restarts except the password', () async {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.resetForTesting();
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(serverStateProvider.notifier);
    await notifier.configLoaded;

    notifier.updateConfig(
      sharedFolder: r'C:\Shared',
      ftpPort: 2122,
      webDavPort: 8081,
      username: 'user1',
      password: 'secret123',
    );
    await notifier.lastPersist;

    // Simulate an app restart: fresh preference cache and fresh container.
    AppPreferences.resetForTesting();
    final container2 = ProviderContainer();
    addTearDown(container2.dispose);
    final notifier2 = container2.read(serverStateProvider.notifier);
    await notifier2.configLoaded;

    final fresh = container2.read(serverStateProvider);
    expect(fresh.sharedFolder, r'C:\Shared');
    expect(fresh.ftpPort, 2122);
    expect(fresh.webDavPort, 8081);
    expect(fresh.username, 'user1');
    expect(fresh.password, 'admin');
  });
}