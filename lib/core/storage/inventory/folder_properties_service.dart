import 'dart:io';

import 'package:flutter/services.dart';

import '../models/file_entry.dart';
import '../models/transfer_progress.dart';
import '../permissions/permission_recovery.dart';
import '../storage_provider.dart';
import 'file_tree_inventory.dart';
import 'file_tree_inventory_service.dart';

const nativeFolderPropertiesChannel = MethodChannel(
  'fir_file_manager/folder_properties',
);

class FolderPropertiesSnapshot {
  const FolderPropertiesSnapshot({
    required this.root,
    required this.inventory,
    required this.allocatedBytes,
    this.changed,
    this.accessed,
  });

  final FileEntry root;
  final FileTreeInventory inventory;

  /// Physical allocation is only available for local file systems whose
  /// platform runner implements the native metadata channel.
  final int? allocatedBytes;
  final DateTime? changed;
  final DateTime? accessed;
}

/// Canonical owner of the folder Properties calculation.
///
/// Content counts and logical size always come from FileTreeInventoryService,
/// so this dialog cannot silently disagree with copy/archive/sync discovery.
class FolderPropertiesService {
  const FolderPropertiesService({
    MethodChannel channel = nativeFolderPropertiesChannel,
  }) : _channel = channel;

  final MethodChannel _channel;

  Future<FolderPropertiesSnapshot> inspect({
    required StorageProvider provider,
    required String path,
    CancelToken? cancelToken,
  }) async {
    final root = await provider.stat(path);
    DateTime? changed;
    DateTime? accessed;
    if (provider is LocalProviderMarker) {
      try {
        final stat = await FileStat.stat(path);
        changed = stat.changed;
        accessed = stat.accessed;
      } on FileSystemException {
        // The inventory below records the canonical access error.
      }
    }
    final inventory = await const FileTreeInventoryService().scan(
      provider,
      path,
      options: const FileTreeInventoryOptions(followSymbolicLinks: false),
      cancelToken: cancelToken,
    );
    int? allocatedBytes;
    if (provider is LocalProviderMarker &&
        !(cancelToken?.isCancelled ?? false)) {
      try {
        allocatedBytes = await _channel.invokeMethod<int>('allocatedSize', {
          'path': path,
        });
      } on PlatformException {
        allocatedBytes = null;
      } on MissingPluginException {
        allocatedBytes = null;
      }
    }
    return FolderPropertiesSnapshot(
      root: root,
      inventory: inventory,
      allocatedBytes: allocatedBytes,
      changed: changed,
      accessed: accessed,
    );
  }
}
