import 'dart:io';

import 'package:fir_file_manager/features/file_operations/sync_job_models.dart';
import 'package:fir_file_manager/features/file_operations/sync_job_runner.dart';
import 'package:fir_file_manager/features/file_operations/sync_models.dart';
import 'package:fir_file_manager/features/file_operations/sync_scheduler.dart';
import 'package:flutter_test/flutter_test.dart';

SyncJob _job(SyncSchedule schedule, {String id = 'job-1'}) => SyncJob(
  id: id,
  name: 'Yedek',
  source: const SyncEndpoint(
    providerId: 'local',
    path: '/source',
    displayName: 'Source',
  ),
  destination: const SyncEndpoint(
    providerId: 'local',
    path: '/backup',
    displayName: 'Backup',
  ),
  selectionPolicy: const SyncSelectionPolicy(),
  includedPaths: const {},
  excludedPaths: const {},
  schedule: schedule,
  enabled: true,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

void main() {
  const executable = '/Applications/Fir File Manager.app/Contents/MacOS/fir';

  test('a daily job runs the app with its id at the time', () {
    final plist = buildMacosLaunchAgentPlist(
      _job(const SyncSchedule(type: SyncScheduleType.daily, hour: 2)),
      executable: executable,
    );

    expect(
      plist,
      contains(
        '<key>Label</key>'
        '<string>com.firfilemanager.smartsync.job-1</string>',
      ),
    );
    expect(
      plist,
      contains(
        '<string>$executable</string>'
        '<string>--run-sync-id</string><string>job-1</string>',
      ),
    );
    expect(
      plist,
      contains(
        '<key>StartCalendarInterval</key><array><dict>'
        '<key>Hour</key><integer>2</integer>'
        '<key>Minute</key><integer>0</integer></dict></array>',
      ),
    );
  });

  test('weekly days use launchd numbering, Sunday as 0', () {
    final plist = buildMacosLaunchAgentPlist(
      _job(
        const SyncSchedule(
          type: SyncScheduleType.weekly,
          hour: 21,
          minute: 30,
          weekdays: {DateTime.sunday, DateTime.monday},
        ),
      ),
      executable: executable,
    );

    expect(plist, contains('<key>Weekday</key><integer>1</integer>'));
    expect(plist, contains('<key>Weekday</key><integer>0</integer>'));
    expect(plist, isNot(contains('<integer>7</integer>')));
  });

  test('a one-time job names its month and day', () {
    final plist = buildMacosLaunchAgentPlist(
      _job(
        SyncSchedule(
          type: SyncScheduleType.once,
          onceAt: DateTime(2027, 3, 14, 9, 5),
        ),
      ),
      executable: executable,
    );

    expect(
      plist,
      contains(
        '<key>Month</key><integer>3</integer>'
        '<key>Day</key><integer>14</integer>'
        '<key>Hour</key><integer>9</integer>'
        '<key>Minute</key><integer>5</integer>',
      ),
    );
  });

  test('a manual job has no agent', () {
    expect(
      () => buildMacosLaunchAgentPlist(
        _job(const SyncSchedule()),
        executable: executable,
      ),
      throwsA(isA<SyncScheduleException>()),
    );
  });

  test('special characters are escaped', () {
    final plist = buildMacosLaunchAgentPlist(
      _job(const SyncSchedule(type: SyncScheduleType.daily), id: 'a&b<c>'),
      executable: '/tmp/x"y',
    );

    expect(plist, contains('a&amp;b&lt;c&gt;'));
    expect(plist, contains('/tmp/x&quot;y'));
  });

  test(
    'macOS accepts the agent file',
    () async {
      final folder = Directory.systemTemp.createTempSync('fir-launchd-');
      addTearDown(() => folder.deleteSync(recursive: true));
      final file = File('${folder.path}/agent.plist')
        ..writeAsStringSync(
          buildMacosLaunchAgentPlist(
            _job(
              const SyncSchedule(
                type: SyncScheduleType.weekly,
                weekdays: {DateTime.monday, DateTime.friday},
              ),
            ),
            executable: executable,
          ),
        );

      final result = await Process.run('plutil', ['-lint', file.path]);

      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    },
    skip: Platform.isMacOS ? false : 'plutil exists only on macOS',
  );

  test('the yearly repeat of a one-time job is skipped', () {
    final job = _job(
      SyncSchedule(type: SyncScheduleType.once, onceAt: DateTime(2026, 3, 14)),
    );

    expect(isStaleScheduledRun(job, DateTime(2026, 3, 14, 0, 1)), isFalse);
    expect(isStaleScheduledRun(job, DateTime(2027, 3, 14)), isTrue);
    expect(
      isStaleScheduledRun(
        _job(const SyncSchedule(type: SyncScheduleType.daily)),
        DateTime(2030),
      ),
      isFalse,
    );
  });
}
