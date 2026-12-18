import 'dart:io';

import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/features/file_operations/file_open_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FileOpenService file defaults', () {
    test('identifies images for firfoto opening', () {
      expect(isImageFilePath('test.png'), isTrue);
      expect(isImageFilePath('test.jpg'), isTrue);
      expect(isImageFilePath('test.jpeg'), isTrue);
      expect(isImageFilePath('test.webp'), isTrue);
      expect(isImageFilePath('test.svg'), isTrue);
      expect(isImageFilePath('test.heic'), isTrue);
      expect(isImageFilePath('test.txt'), isFalse);
    });

    test('identifies text files for text editor opening', () {
      expect(isTextFilePath('readme.txt'), isTrue);
      expect(isTextFilePath('notes.md'), isTrue);
      expect(isTextFilePath('data.json'), isTrue);
      expect(isTextFilePath('main.dart'), isTrue);
      expect(isTextFilePath('app.yaml'), isTrue);
      expect(isTextFilePath('image.png'), isFalse);
    });

    test('resolves firfoto command candidates for macOS', () {
      final commands = resolveFirFotoCommands(
        platform: FileOpenPlatform.macOS,
        path: '/tmp/example.jpg',
      );
      expect(commands.any((c) => c.arguments.contains('com.firfoto.viewer')), isTrue);
      expect(commands.any((c) => c.arguments.contains('FirFoto Viewer')), isTrue);
    });
  });

  group('FileEntry and size formatting', () {
    test('folder entries represent directories without hardcoded size', () {
      final folder = FileEntry(
        name: 'MyFolder',
        path: '/tmp/MyFolder',
        isDirectory: true,
        size: 0,
        modified: DateTime(2026, 11, 7),
      );
      expect(folder.isDirectory, isTrue);
    });
  });
}
