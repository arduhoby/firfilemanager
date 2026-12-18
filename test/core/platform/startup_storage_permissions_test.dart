import 'package:fir_file_manager/core/platform/startup_storage_permissions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Android requests storage permissions in the established order',
    () async {
      final requester = _Requester();
      await requestStartupStoragePermissions(
        isAndroid: true,
        isIOS: false,
        requester: requester,
      );
      expect(requester.calls, <String>['storage', 'manage', 'notification']);
    },
  );

  test('desktop does not request mobile storage permissions', () async {
    final requester = _Requester();
    await requestStartupStoragePermissions(
      isAndroid: false,
      isIOS: false,
      requester: requester,
    );
    expect(requester.calls, isEmpty);
  });
}

class _Requester implements StartupStoragePermissionRequester {
  final calls = <String>[];

  @override
  Future<void> requestManageExternalStorage() async => calls.add('manage');

  @override
  Future<void> requestNotification() async => calls.add('notification');

  @override
  Future<void> requestStorage() async => calls.add('storage');
}
