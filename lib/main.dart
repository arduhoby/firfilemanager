import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'l10n/generated/app_localizations.dart';
import 'core/router/app_router.dart';
import 'core/platform/startup_storage_permissions.dart';
import 'core/settings/settings_provider.dart';
import 'core/theme/app_fonts.dart';
import 'core/theme/app_theme.dart';
import 'features/file_operations/sync_job_models.dart';
import 'features/file_operations/sync_job_runner.dart';

import 'dart:io';
import 'dart:ui' show PlatformDispatcher;
import 'package:flutter/services.dart';

Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();

  // A release build shows Flutter's grey error screen for any uncaught build
  // error, and shows nothing at all for an uncaught async error. Both used to
  // hide the real cause behind "the window went grey". Log the cause so the
  // next report names it instead of guessing.
  //
  // Written to a file as well as the console: a .app started from Finder or
  // from /Applications has nowhere for stdout to go, so the console copy is
  // lost and there is nothing to read afterwards.
  final errorLog = _openErrorLog();
  void recordError(String message) {
    debugPrint(message);
    final sink = errorLog;
    if (sink == null) return;
    try {
      sink.writeln('${DateTime.now().toIso8601String()} $message');
      sink.flush();
    } catch (_) {
      // Losing the log must never take the app down with it.
    }
  }

  FlutterError.onError = (details) {
    recordError(
      'FLUTTER ERROR: ${details.exceptionAsString()}\n${details.stack}',
    );
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    recordError('UNCAUGHT ERROR: $error\n$stack');
    return true;
  };

  final jobIdIndex = arguments.indexOf('--run-sync-id');
  final jobNameIndex = arguments.indexOf('--run-sync');
  if (jobIdIndex >= 0 || jobNameIndex >= 0) {
    final container = ProviderContainer();
    try {
      final runner = container.read(syncJobRunnerProvider.notifier);
      final report = jobIdIndex >= 0
          ? await runner.runById(
              arguments[jobIdIndex + 1],
              trigger: SyncRunTrigger.commandLine,
            )
          : await runner.runByName(
              arguments[jobNameIndex + 1],
              trigger: SyncRunTrigger.commandLine,
            );
      exit(report.outcome == SyncRunOutcome.success ? 0 : 1);
    } on SyncRunSkipped {
      exit(0);
    } catch (error) {
      stderr.writeln(error);
      exit(1);
    } finally {
      container.dispose();
    }
  }

  if (Platform.isAndroid || Platform.isIOS) {
    await requestCurrentStartupStoragePermissions();
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeRight,
      DeviceOrientation.landscapeLeft,
    ]);
  }

  runApp(const ProviderScope(child: FirFileManagerApp()));
}

@pragma('vm:entry-point')
Future<void> smartSyncBackgroundMain(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (arguments.isEmpty) {
    throw StateError('A synchronization job ID is required.');
  }
  final container = ProviderContainer();
  var succeeded = false;
  try {
    final report = await container
        .read(syncJobRunnerProvider.notifier)
        .runById(arguments.first, trigger: SyncRunTrigger.scheduled);
    succeeded = report.outcome == SyncRunOutcome.success;
  } finally {
    try {
      await const MethodChannel(
        'fir_file_manager/sync_background',
      ).invokeMethod<void>('complete', {'succeeded': succeeded});
    } finally {
      container.dispose();
    }
  }
}

/// Root widget for the Fir File Manager application.
class FirFileManagerApp extends ConsumerWidget {
  const FirFileManagerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: 'Fir File Manager',
      debugShowCheckedModeBanner: false,

      // Theme
      theme: AppFonts.applyMenu(
        AppTheme.light,
        family: settings.menuFontFamily,
        size: settings.menuFontSize,
      ),
      darkTheme: AppFonts.applyMenu(
        AppTheme.dark,
        family: settings.menuFontFamily,
        size: settings.menuFontSize,
      ),
      themeMode: settings.flutterThemeMode,

      // Localization
      locale: settings.locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],

      // Router
      routerConfig: router,
    );
  }
}

/// Opens `~/Library/Logs/FirFileManager/runtime.log` for appending.
///
/// Returns null when the directory cannot be created or the file cannot be
/// opened; the app then simply runs without a file log.
IOSink? _openErrorLog() {
  try {
    final home = Platform.environment['HOME'];
    if (home == null || home.isEmpty) return null;
    final directory = Directory('$home/Library/Logs/FirFileManager');
    if (!directory.existsSync()) directory.createSync(recursive: true);
    return File(
      '${directory.path}/runtime.log',
    ).openWrite(mode: FileMode.append);
  } catch (_) {
    return null;
  }
}
