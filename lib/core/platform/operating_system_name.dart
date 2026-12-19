import 'dart:io';

/// The name people use for the system this app runs on.
String operatingSystemName() => switch (Platform.operatingSystem) {
  'macos' => 'macOS',
  'windows' => 'Windows',
  'linux' => 'Linux',
  'android' => 'Android',
  'ios' => 'iOS',
  final other => other,
};
