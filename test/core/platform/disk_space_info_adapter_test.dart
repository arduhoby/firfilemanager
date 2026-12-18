import 'package:fir_file_manager/core/platform/disk_space_info_adapter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Windows and Android use only their own disk-space commands', () async {
    final windowsCommands = <String>[];
    final windows = DiskSpaceInfoAdapter(
      platform: DiskSpacePlatform.windows,
      totalSpace: (_) async => null,
      freeSpace: (_) async => null,
      runProcess: (executable, arguments) async {
        windowsCommands.add(executable);
        return const DiskSpaceProcessResult(exitCode: 0, stdout: '100 40');
      },
    );
    final androidCommands = <String>[];
    final android = DiskSpaceInfoAdapter(
      platform: DiskSpacePlatform.android,
      totalSpace: (_) async => null,
      freeSpace: (_) async => null,
      runProcess: (executable, arguments) async {
        androidCommands.add(executable);
        return const DiskSpaceProcessResult(
          exitCode: 0,
          stdout: 'Filesystem 1024-blocks Used Available Capacity Mounted on\n/data 100 60 40 60% /data',
        );
      },
    );

    expect((await windows.getDiskSpaceInfo(r'C:\data'))?.freeBytes, 40);
    expect((await android.getDiskSpaceInfo('/data'))?.freeBytes, 40 * 1024);
    expect(windowsCommands, ['powershell.exe']);
    expect(androidCommands, ['/system/bin/df']);
  });
}
