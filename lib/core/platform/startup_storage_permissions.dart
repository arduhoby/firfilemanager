import 'dart:io';

import 'package:permission_handler/permission_handler.dart';

abstract interface class StartupStoragePermissionRequester {
  Future<void> requestStorage();
  Future<void> requestManageExternalStorage();
  Future<void> requestNotification();
}

class PermissionHandlerStartupStorageRequester
    implements StartupStoragePermissionRequester {
  const PermissionHandlerStartupStorageRequester();

  @override
  Future<void> requestStorage() async => Permission.storage.request();

  @override
  Future<void> requestManageExternalStorage() async =>
      Permission.manageExternalStorage.request();

  @override
  Future<void> requestNotification() async => Permission.notification.request();
}

Future<void> requestStartupStoragePermissions({
  required bool isAndroid,
  required bool isIOS,
  required StartupStoragePermissionRequester requester,
}) async {
  if (!isAndroid && !isIOS) return;
  await requester.requestStorage();
  if (isAndroid) {
    await requester.requestManageExternalStorage();
    await requester.requestNotification();
  }
}

Future<void> requestCurrentStartupStoragePermissions() =>
    requestStartupStoragePermissions(
      isAndroid: Platform.isAndroid,
      isIOS: Platform.isIOS,
      requester: const PermissionHandlerStartupStorageRequester(),
    );
