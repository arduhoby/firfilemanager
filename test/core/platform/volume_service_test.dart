import 'dart:io';

import 'package:fir_file_manager/core/platform/volume_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('VolumeService.canEject', () {
    test('never offers safe eject for the Windows system drive', () {
      if (!Platform.isWindows) return;

      final systemDrive = Platform.environment['SystemDrive'] ?? 'C:';
      expect(VolumeService.canEject('$systemDrive\\'), isFalse);
    });

    test('offers safe eject for a non-system Windows drive path', () {
      if (!Platform.isWindows) return;

      final systemDrive = Platform.environment['SystemDrive'] ?? 'C:';
      final candidate = systemDrive.toUpperCase() == 'D:' ? 'E:' : 'D:';
      expect(VolumeService.canEject('$candidate\\'), isTrue);
    });

    test('does not treat ordinary folders as ejectable volumes', () {
      expect(VolumeService.canEject('C:\\Users'), isFalse);
    });
  });
}
