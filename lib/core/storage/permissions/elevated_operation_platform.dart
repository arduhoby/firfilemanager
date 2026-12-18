import 'dart:io';

abstract interface class ElevatedOperationPlatform {
  bool get supportsElevation;
}

class CurrentElevatedOperationPlatform implements ElevatedOperationPlatform {
  const CurrentElevatedOperationPlatform();

  @override
  bool get supportsElevation => Platform.isWindows || Platform.isMacOS;
}
