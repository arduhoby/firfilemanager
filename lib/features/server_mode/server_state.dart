import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../../core/persistence/app_preferences.dart';
import '../../core/server/ftp_server.dart';
import '../../core/server/webdav_server.dart';

part 'server_state.g.dart';

enum ServerType { ftp, webdav }

class ServerConfigState {
  final bool isFtpRunning;
  final bool isWebDavRunning;
  final String sharedFolder;
  final int ftpPort;
  final int webDavPort;
  final String username;
  final String password;
  final List<String> activeConnections;
  final List<String> logs;

  const ServerConfigState({
    this.isFtpRunning = false,
    this.isWebDavRunning = false,
    this.sharedFolder = '',
    this.ftpPort = 2121,
    this.webDavPort = 8080,
    this.username = 'admin',
    this.password = 'admin',
    this.activeConnections = const [],
    this.logs = const [],
  });

  ServerConfigState copyWith({
    bool? isFtpRunning,
    bool? isWebDavRunning,
    String? sharedFolder,
    int? ftpPort,
    int? webDavPort,
    String? username,
    String? password,
    List<String>? activeConnections,
    List<String>? logs,
  }) {
    return ServerConfigState(
      isFtpRunning: isFtpRunning ?? this.isFtpRunning,
      isWebDavRunning: isWebDavRunning ?? this.isWebDavRunning,
      sharedFolder: sharedFolder ?? this.sharedFolder,
      ftpPort: ftpPort ?? this.ftpPort,
      webDavPort: webDavPort ?? this.webDavPort,
      username: username ?? this.username,
      password: password ?? this.password,
      activeConnections: activeConnections ?? this.activeConnections,
      logs: logs ?? this.logs,
    );
  }
}

@visibleForTesting
const kServerSharedFolderPref = 'server_shared_folder';
@visibleForTesting
const kServerFtpPortPref = 'server_ftp_port';
@visibleForTesting
const kServerWebDavPortPref = 'server_webdav_port';
@visibleForTesting
const kServerUsernamePref = 'server_username';

@Riverpod(keepAlive: true)
class ServerState extends _$ServerState {
  FtpServerInstance? _ftpServer;
  WebDavServerInstance? _webDavServer;
  bool _configMutated = false;
  final Completer<void> _configLoadCompleter = Completer<void>();
  @visibleForTesting
  Future<void> lastPersist = Future<void>.value();

  @visibleForTesting
  Future<void> get configLoaded => _configLoadCompleter.future;

  @override
  ServerConfigState build() {
    String defaultFolder = '';
    try {
      if (Platform.isMacOS || Platform.isLinux) {
        defaultFolder = Platform.environment['HOME'] ?? '';
      } else if (Platform.isWindows) {
        defaultFolder = Platform.environment['USERPROFILE'] ?? '';
      }
    } catch (_) {}
    unawaited(_loadPersistedConfig(defaultFolder));
    return ServerConfigState(sharedFolder: defaultFolder);
  }

  Future<void> _loadPersistedConfig(String defaultFolder) async {
    try {
      if (_configMutated) return;
      final prefs = await AppPreferences.getInstance();
      final folder = prefs.getString(kServerSharedFolderPref) ?? defaultFolder;
      final ftpPort = prefs.getInt(kServerFtpPortPref) ?? 2121;
      final webDavPort = prefs.getInt(kServerWebDavPortPref) ?? 8080;
      final username = prefs.getString(kServerUsernamePref) ?? 'admin';
      if (_configMutated) return;
      state = state.copyWith(
        sharedFolder: folder,
        ftpPort: ftpPort,
        webDavPort: webDavPort,
        username: username,
      );
    } catch (_) {
    } finally {
      if (!_configLoadCompleter.isCompleted) {
        _configLoadCompleter.complete();
      }
    }
  }

  void updateConfig({
    String? sharedFolder,
    int? ftpPort,
    int? webDavPort,
    String? username,
    String? password,
  }) {
    _configMutated = true;
    state = state.copyWith(
      sharedFolder: sharedFolder,
      ftpPort: ftpPort,
      webDavPort: webDavPort,
      username: username,
      password: password,
    );
    unawaited(lastPersist = _persistConfig());
  }

  Future<void> _persistConfig() async {
    try {
      final prefs = await AppPreferences.getInstance();
      await prefs.setString(kServerSharedFolderPref, state.sharedFolder);
      await prefs.setInt(kServerFtpPortPref, state.ftpPort);
      await prefs.setInt(kServerWebDavPortPref, state.webDavPort);
      await prefs.setString(kServerUsernamePref, state.username);
    } catch (_) {}
  }

  void addLog(String message) {
    final timeStr = DateTime.now().toLocal().toString().split(' ')[1].substring(0, 8);
    state = state.copyWith(
      logs: [...state.logs, '[$timeStr] $message'],
    );
    // Print to Flutter console so the developer can see it in terminal logs
    print('SERVER LOG: $message');
  }

  void clearLogs() {
    state = state.copyWith(logs: []);
  }

  Future<void> startFtp() async {
    if (state.isFtpRunning) return;
    if (state.sharedFolder.isEmpty) {
      addLog('Error: Shared folder is not set.');
      return;
    }
    state = state.copyWith(isFtpRunning: true);

    try {
      _ftpServer = FtpServerInstance(
        sharedRoot: state.sharedFolder,
        port: state.ftpPort,
        username: state.username,
        password: state.password,
        onLog: (msg) {
          addLog('[FTP] $msg');
        },
        onClientConnection: (ip, connected) {
          final current = List<String>.from(state.activeConnections);
          if (connected) {
            if (!current.contains(ip)) {
              current.add(ip);
            }
          } else {
            current.remove(ip);
          }
          state = state.copyWith(activeConnections: current);
        },
      );

      await _ftpServer!.start();
      addLog('FTP Server successfully started.');
    } catch (e) {
      state = state.copyWith(isFtpRunning: false);
      addLog('Failed to start FTP Server: $e');
      _ftpServer = null;
    }
  }

  Future<void> stopFtp() async {
    if (!state.isFtpRunning) return;
    state = state.copyWith(isFtpRunning: false, activeConnections: []);
    try {
      await _ftpServer?.stop();
      _ftpServer = null;
      addLog('FTP Server stopped.');
    } catch (e) {
      state = state.copyWith(isFtpRunning: true);
      addLog('Error stopping FTP Server: $e');
    }
  }

  Future<void> startWebDav() async {
    if (state.isWebDavRunning) return;
    if (state.sharedFolder.isEmpty) {
      addLog('Error: Shared folder is not set.');
      return;
    }
    state = state.copyWith(isWebDavRunning: true);

    try {
      _webDavServer = WebDavServerInstance(
        sharedRoot: state.sharedFolder,
        port: state.webDavPort,
        username: state.username,
        password: state.password,
        onLog: (msg) {
          addLog('[WebDAV] $msg');
        },
        onClientConnection: (ip, connected) {
          final current = List<String>.from(state.activeConnections);
          if (connected) {
            if (!current.contains(ip)) {
              current.add(ip);
            }
          } else {
            current.remove(ip);
          }
          state = state.copyWith(activeConnections: current);
        },
      );

      await _webDavServer!.start();
      addLog('WebDAV Server successfully started.');
    } catch (e) {
      state = state.copyWith(isWebDavRunning: false);
      addLog('Failed to start WebDAV Server: $e');
      _webDavServer = null;
    }
  }

  Future<void> stopWebDav() async {
    if (!state.isWebDavRunning) return;
    state = state.copyWith(isWebDavRunning: false, activeConnections: []);
    try {
      await _webDavServer?.stop();
      _webDavServer = null;
      addLog('WebDAV Server stopped.');
    } catch (e) {
      state = state.copyWith(isWebDavRunning: true);
      addLog('Error stopping WebDAV Server: $e');
    }
  }
}
