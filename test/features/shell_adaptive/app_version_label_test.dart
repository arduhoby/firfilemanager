import 'dart:io';

import 'package:fir_file_manager/features/settings/settings_dialog.dart';
import 'package:fir_file_manager/features/shell_adaptive/widgets/app_version_label.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  Widget host(String version) => ProviderScope(
    overrides: [
      packageInfoProvider.overrideWith(
        (ref) async => PackageInfo(
          appName: 'Fir File Manager',
          packageName: 'fir_file_manager',
          version: version,
          buildNumber: '6',
        ),
      ),
    ],
    child: const MaterialApp(
      home: Scaffold(
        body: Stack(
          children: [
            Positioned(right: 10, bottom: 6, child: AppVersionLabel()),
          ],
        ),
      ),
    ),
  );

  testWidgets('shows the installed version without the build number', (
    tester,
  ) async {
    await tester.pumpWidget(host('1.3.0'));
    await tester.pump();
    expect(find.text('v1.3.0'), findsOneWidget);
    expect(find.textContaining('+6'), findsNothing);
  });

  testWidgets('never takes clicks meant for what is underneath', (
    tester,
  ) async {
    await tester.pumpWidget(host('1.3.0'));
    await tester.pump();
    expect(
      find.ancestor(
        of: find.text('v1.3.0'),
        matching: find.byType(IgnorePointer),
      ),
      findsWidgets,
    );
    final pointer = tester.widget<IgnorePointer>(
      find
          .ancestor(
            of: find.text('v1.3.0'),
            matching: find.byType(IgnorePointer),
          )
          .first,
    );
    expect(pointer.ignoring, isTrue);
  });

  test('the release is 1.5.0', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(
      RegExp(r'^version: 1\.5\.0\+\d+$', multiLine: true).hasMatch(pubspec),
      isTrue,
    );
  });
}
