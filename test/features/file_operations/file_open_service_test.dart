import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/features/file_operations/file_open_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/storage/mock_storage_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() {
    messenger.setMockMethodCallHandler(nativeFileActionsChannel, null);
  });

  group('resolveFileOpenCommand', () {
    test('uses each platform default application command', () {
      const path = '/tmp/report with spaces.txt';

      final macOS = resolveFileOpenCommand(
        platform: FileOpenPlatform.macOS,
        operation: FileOpenOperation.defaultApplication,
        path: path,
      );
      final windows = resolveFileOpenCommand(
        platform: FileOpenPlatform.windows,
        operation: FileOpenOperation.defaultApplication,
        path: path,
      );
      final linux = resolveFileOpenCommand(
        platform: FileOpenPlatform.linux,
        operation: FileOpenOperation.defaultApplication,
        path: path,
      );

      expect(macOS?.executable, 'open');
      expect(macOS?.arguments, [path]);
      expect(windows?.executable, 'cmd');
      expect(windows?.arguments, ['/c', 'start', '', path]);
      expect(linux?.executable, 'xdg-open');
      expect(linux?.arguments, [path]);
    });

    test('passes a selected application and file as separate arguments', () {
      const applicationPath = '/opt/My Editor/bin/editor';
      const filePath = '/tmp/a file; rm -rf.txt';

      final command = resolveFileOpenCommand(
        platform: FileOpenPlatform.linux,
        operation: FileOpenOperation.application,
        path: filePath,
        applicationPath: applicationPath,
      );

      expect(command?.executable, applicationPath);
      expect(command?.arguments, [filePath]);
      expect(command?.waitForExit, isFalse);
    });

    test('rejects unsupported platforms and empty application paths', () {
      expect(
        resolveFileOpenCommand(
          platform: FileOpenPlatform.unsupported,
          operation: FileOpenOperation.defaultApplication,
          path: '/tmp/file.txt',
        ),
        isNull,
      );
      expect(
        resolveFileOpenCommand(
          platform: FileOpenPlatform.linux,
          operation: FileOpenOperation.application,
          path: '/tmp/file.txt',
          applicationPath: '',
        ),
        isNull,
      );
    });
  });

  group('platform editors', () {
    test('uses TextEdit on macOS', () {
      final command = resolvePlatformEditorCommand(
        platform: FileOpenPlatform.macOS,
        path: '/tmp/file.txt',
      );

      expect(command?.executable, 'open');
      expect(command?.arguments, ['-e', '/tmp/file.txt']);
      expect(preferredEditorName(FileOpenPlatform.macOS), 'TextEdit');
    });

    test('uses Notepad on Windows', () {
      final command = resolvePlatformEditorCommand(
        platform: FileOpenPlatform.windows,
        path: r'C:\Documents\file.txt',
      );

      expect(command?.executable, 'notepad.exe');
      expect(command?.arguments, [r'C:\Documents\file.txt']);
      expect(command?.waitForExit, isFalse);
      expect(preferredEditorName(FileOpenPlatform.windows), 'Notepad');
    });

    test('launches Kate directly on Linux', () {
      final command = resolveKateOpenCommand(
        katePath: '/usr/bin/kate',
        filePath: '/tmp/file.txt',
      );

      expect(command.executable, '/usr/bin/kate');
      expect(command.arguments, ['/tmp/file.txt']);
      expect(command.waitForExit, isFalse);
      expect(preferredEditorName(FileOpenPlatform.linux), 'Kate');
    });

    test(
      'delegates Android editing to the native file action channel',
      () async {
        MethodCall? receivedCall;
        messenger.setMockMethodCallHandler(nativeFileActionsChannel, (
          call,
        ) async {
          receivedCall = call;
          return true;
        });

        final opened = await invokeNativeFileAction(
          'editFile',
          '/storage/emulated/0/Download/file.txt',
        );

        expect(opened, isTrue);
        expect(receivedCall?.method, 'editFile');
        expect(receivedCall?.arguments, {
          'path': '/storage/emulated/0/Download/file.txt',
        });
        expect(preferredEditorName(FileOpenPlatform.android), isNull);
      },
    );

    test('reports a failed Android native action', () async {
      messenger.setMockMethodCallHandler(nativeFileActionsChannel, (
        call,
      ) async {
        throw PlatformException(code: 'EDITOR_NOT_FOUND');
      });

      expect(
        await invokeNativeFileAction('editFile', '/tmp/file.txt'),
        isFalse,
      );
    });
  });

  group('terminal commands', () {
    test('supports Windows, macOS, and Linux desktops', () {
      expect(supportsTerminalOpen(FileOpenPlatform.windows), isTrue);
      expect(supportsTerminalOpen(FileOpenPlatform.macOS), isTrue);
      expect(supportsTerminalOpen(FileOpenPlatform.linux), isTrue);
      expect(supportsTerminalOpen(FileOpenPlatform.android), isFalse);
    });

    test('allows local and mounted drives but blocks remote providers', () {
      final localProvider = LocalProvider();
      final remoteProvider = MockStorageProvider();

      expect(
        supportsTerminalOpenForProvider(
          platform: FileOpenPlatform.windows,
          provider: localProvider,
        ),
        isTrue,
      );
      expect(
        supportsTerminalOpenForProvider(
          platform: FileOpenPlatform.linux,
          provider: localProvider,
        ),
        isTrue,
      );
      expect(
        supportsTerminalOpenForProvider(
          platform: FileOpenPlatform.windows,
          provider: remoteProvider,
        ),
        isFalse,
      );
      expect(
        supportsTerminalOpenForProvider(
          platform: FileOpenPlatform.android,
          provider: localProvider,
        ),
        isFalse,
      );
    });

    test('opens macOS Terminal at the selected directory', () {
      final commands = resolveTerminalOpenCommands(
        platform: FileOpenPlatform.macOS,
        path: '/Users/test/My Project',
      );

      expect(commands, hasLength(1));
      expect(commands.single.executable, 'open');
      expect(commands.single.arguments, [
        '-a',
        'Terminal',
        '/Users/test/My Project',
      ]);
    });

    test('uses Windows Terminal with a PowerShell fallback', () {
      final commands = resolveTerminalOpenCommands(
        platform: FileOpenPlatform.windows,
        path: r"C:\Work\Melih's Project",
      );

      expect(commands.first.executable, 'wt.exe');
      expect(commands.first.arguments, ['-d', r"C:\Work\Melih's Project"]);
      expect(commands[1].executable, 'cmd.exe');
      expect(commands[1].arguments, contains('-EncodedCommand'));
      expect(
        commands[1].arguments.join(' '),
        isNot(contains(r"C:\Work\Melih's Project")),
      );
    });

    test('provides common Linux terminal fallbacks', () {
      final commands = resolveTerminalOpenCommands(
        platform: FileOpenPlatform.linux,
        path: '/home/test/My Project',
      );

      expect(commands.map((command) => command.executable), [
        'x-terminal-emulator',
        'gnome-terminal',
        'konsole',
        'xfce4-terminal',
        'kitty',
      ]);
    });
  });

  group('fallbacks when the preferred application is missing', () {
    // A machine without FirFoto used to get "could not open" for every image,
    // even though the system default could open it fine.
    test('image paths still have a default-application command', () {
      final command = resolveFileOpenCommand(
        platform: FileOpenPlatform.macOS,
        operation: FileOpenOperation.defaultApplication,
        path: '/tmp/photo.jpg',
      );
      expect(command, isNotNull);
      expect(command!.executable, 'open');
      expect(command.arguments, ['/tmp/photo.jpg']);
    });

    test('every FirFoto probe fails when the app is absent', () {
      final commands = resolveFirFotoCommands(
        platform: FileOpenPlatform.macOS,
        path: '/tmp/photo.jpg',
        environment: const {'HOME': '/Users/someone'},
      );
      expect(commands, isNotEmpty);
      // Every probe targets FirFoto specifically; none of them is the system
      // default, so the caller has to fall back on its own rather than
      // reporting a failure when the app is absent.
      for (final command in commands) {
        expect(
          command.arguments.join(' '),
          anyOf(contains('-a'), contains('-b')),
        );
        expect(command.arguments.last, '/tmp/photo.jpg');
      }
    });
  });

  group('file extension classification', () {
    test('classifies image file paths correctly', () {
      expect(isImageFilePath('/path/to/image.png'), isTrue);
      expect(isImageFilePath('/path/to/PHOTO.JPG'), isTrue);
      expect(isImageFilePath('pic.jpeg'), isTrue);
      expect(isImageFilePath('graphic.webp'), isTrue);
      expect(isImageFilePath('drawing.svg'), isTrue);
      expect(isImageFilePath('photo.heic'), isTrue);

      expect(isImageFilePath('document.pdf'), isFalse);
      expect(isImageFilePath('code.dart'), isFalse);
      expect(isImageFilePath('notes.txt'), isFalse);
      expect(isImageFilePath('archive.zip'), isFalse);
    });

    test('classifies text file paths correctly', () {
      expect(isTextFilePath('/path/to/notes.txt'), isTrue);
      expect(isTextFilePath('/path/to/README.MD'), isTrue);
      expect(isTextFilePath('main.dart'), isTrue);
      expect(isTextFilePath('config.json'), isTrue);
      expect(isTextFilePath('application.yaml'), isTrue);
      expect(isTextFilePath('system.log'), isTrue);
      expect(isTextFilePath('script.py'), isTrue);

      expect(isTextFilePath('image.png'), isFalse);
      expect(isTextFilePath('archive.tar.gz'), isFalse);
      expect(isTextFilePath('binary.exe'), isFalse);
    });

    test('handles files without extensions or edge cases', () {
      expect(extractFileExtension('no_extension'), '');
      expect(extractFileExtension('/path.with.dots/no_ext'), '');
      expect(extractFileExtension('.gitignore'), 'gitignore');
      expect(extractFileExtension('trailing_dot.'), '');
    });
  });

  group('resolveFirFotoCommands', () {
    test('resolves macOS FirFoto commands with bundle id and app names', () {
      final commands = resolveFirFotoCommands(
        platform: FileOpenPlatform.macOS,
        path: '/tmp/test.png',
        environment: {'HOME': '/Users/tester'},
      );

      expect(commands, isNotEmpty);
      expect(commands.first.executable, 'open');
      expect(commands.first.arguments, [
        '-b',
        'com.firfoto.viewer',
        '/tmp/test.png',
      ]);
      expect(commands[1].arguments, ['-a', 'FirFoto Viewer', '/tmp/test.png']);
      expect(commands[2].arguments, ['-a', 'FirFoto', '/tmp/test.png']);
      expect(
        commands.any(
          (cmd) => cmd.arguments.contains('/Applications/FirFoto Viewer.app'),
        ),
        isTrue,
      );
    });

    test('resolves Windows FirFoto commands with executable fallbacks', () {
      final commands = resolveFirFotoCommands(
        platform: FileOpenPlatform.windows,
        path: r'C:\Users\test\image.jpg',
        environment: {
          'LOCALAPPDATA': r'C:\Users\test\AppData\Local',
          'ProgramFiles': r'C:\Program Files',
        },
      );

      expect(commands, isNotEmpty);
      expect(
        commands.any((cmd) => cmd.executable.contains('FirFoto.exe')),
        isTrue,
      );
      expect(commands.last.executable, 'firfoto.exe');
      expect(commands.last.arguments, [r'C:\Users\test\image.jpg']);
    });

    test('resolves Linux FirFoto commands', () {
      final commands = resolveFirFotoCommands(
        platform: FileOpenPlatform.linux,
        path: '/home/user/photo.png',
      );

      expect(commands.map((cmd) => cmd.executable), [
        'firfoto',
        'firfoto-viewer',
      ]);
      expect(commands.first.arguments, ['/home/user/photo.png']);
    });

    test('returns empty for unsupported platforms', () {
      expect(
        resolveFirFotoCommands(
          platform: FileOpenPlatform.android,
          path: '/sdcard/pic.png',
        ),
        isEmpty,
      );
      expect(
        resolveFirFotoCommands(
          platform: FileOpenPlatform.unsupported,
          path: '/sdcard/pic.png',
        ),
        isEmpty,
      );
    });
  });
}
