import 'dart:io';

import 'package:flutter/services.dart';

import '../inventory/file_tree_inventory.dart';
import '../inventory/file_tree_inventory_service.dart';
import '../inventory/file_tree_verification_service.dart';
import '../models/file_entry.dart';
import '../models/transfer_progress.dart';
import '../providers/local_provider.dart';
import 'elevated_operation_platform.dart';

class ElevatedOperationResult {
  const ElevatedOperationResult({
    required this.completed,
    required this.verifiedFiles,
    required this.expectedFiles,
    this.error,
  });

  final bool completed;
  final int verifiedFiles;
  final int expectedFiles;
  final String? error;
}

class _ElevatedSourcePlan {
  const _ElevatedSourcePlan({
    required this.root,
    required this.inventory,
    required this.preparedFiles,
    required this.targetPath,
  });

  final FileEntry root;
  final FileTreeInventory inventory;
  final List<PreparedFileVerification> preparedFiles;
  final String targetPath;
}

/// The single Dart owner of administrator-authorized file operations.
///
/// The platform channel receives only a fixed operation name and explicit
/// source/target paths. It never receives a password or arbitrary command.
/// Copy/move sources are counted before elevation and every target is
/// re-scanned for the same logical file count after the native helper returns.
class ElevatedFileOperationService {
  const ElevatedFileOperationService({
    MethodChannel channel = const MethodChannel(
      'fir_file_manager/elevated_operations',
    ),
    ElevatedOperationPlatform platform =
        const CurrentElevatedOperationPlatform(),
  }) : _channel = channel,
       _platform = platform;

  final MethodChannel _channel;
  final ElevatedOperationPlatform _platform;
  static const _inventory = FileTreeInventoryService();
  static const _verification = FileTreeVerificationService();

  Future<ElevatedOperationResult> executeAndVerify(
    PermissionRecoveryRequest request,
  ) async {
    if (!_platform.supportsElevation) {
      return const ElevatedOperationResult(
        completed: false,
        verifiedFiles: 0,
        expectedFiles: 0,
        error: 'Yönetici yetkisi yalnız Windows ve macOS üzerinde desteklenir.',
      );
    }
    if (request.sourcePaths.isEmpty) {
      return const ElevatedOperationResult(
        completed: false,
        verifiedFiles: 0,
        expectedFiles: 0,
        error: 'Yetkili işlem için seçilmiş yol yok.',
      );
    }

    final provider = LocalProvider();
    Directory? stagingDirectory;
    try {
      final plans = <_ElevatedSourcePlan>[];
      final executionSourcePaths = List<String>.from(request.sourcePaths);
      var expectedFiles = 0;
      if (request.operation == PermissionRecoveryOperation.copy ||
          request.operation == PermissionRecoveryOperation.move) {
        final destination = request.destinationPath;
        if (destination == null || destination.isEmpty) {
          return const ElevatedOperationResult(
            completed: false,
            verifiedFiles: 0,
            expectedFiles: 0,
            error: 'Kopyalama/taşıma için hedef klasör belirtilmedi.',
          );
        }
        if (request.targetPaths.length != request.sourcePaths.length ||
            request.targetPaths.any((path) => path.isEmpty)) {
          return const ElevatedOperationResult(
            completed: false,
            verifiedFiles: 0,
            expectedFiles: 0,
            error:
                'Yetkili kopyalama/taşıma için her kaynak adına bir açık hedef '
                'yolu gerekir.',
          );
        }
        for (
          var sourceIndex = 0;
          sourceIndex < request.sourcePaths.length;
          sourceIndex++
        ) {
          final originalSourcePath = request.sourcePaths[sourceIndex];
          var inventorySourcePath = originalSourcePath;
          FileEntry root;
          FileTreeInventory inventory;
          try {
            root = await provider.stat(inventorySourcePath);
            inventory = await _inventory.scan(
              provider,
              inventorySourcePath,
              options: const FileTreeInventoryOptions(
                followSymbolicLinks: false,
              ),
            );
            final accessDenied = inventory.issues.any(
              (issue) =>
                  issue.errorCode == 1 ||
                  issue.errorCode == 5 ||
                  issue.errorCode == 13,
            );
            if (accessDenied) throw const FileSystemException('Access denied');
          } catch (_) {
            stagingDirectory ??= await Directory.systemTemp.createTemp(
              'fir-elevated-source-',
            );
            final stagedPath = provider.joinPath(
              stagingDirectory.path,
              '$sourceIndex-${provider.basename(originalSourcePath)}',
            );
            final staged = await _channel.invokeMethod<bool>(
              'execute',
              <String, Object?>{
                'operation': PermissionRecoveryOperation.copy.name,
                'sources': [originalSourcePath],
                'targets': [stagedPath],
              },
            );
            if (staged != true) {
              return ElevatedOperationResult(
                completed: false,
                verifiedFiles: 0,
                expectedFiles: expectedFiles,
                error: 'Kaynak envanteri için sistem yetkisi verilmedi.',
              );
            }
            inventorySourcePath = stagedPath;
            executionSourcePaths[sourceIndex] = stagedPath;
            root = await provider.stat(inventorySourcePath);
            inventory = await _inventory.scan(
              provider,
              inventorySourcePath,
              options: const FileTreeInventoryOptions(
                followSymbolicLinks: false,
              ),
            );
          }
          if (!inventory.isComplete) {
            return ElevatedOperationResult(
              completed: false,
              verifiedFiles: 0,
              expectedFiles: expectedFiles,
              error:
                  'Yetkili işlem öncesi kaynak envanteri tamamlanamadı: '
                  '${inventory.issues.map((issue) => issue.message).join('; ')}',
            );
          }
          if (inventory.externalLinkTargetCount > 0) {
            return ElevatedOperationResult(
              completed: false,
              verifiedFiles: 0,
              expectedFiles: expectedFiles,
              error:
                  'Yetkili işlem, seçilen kökün dışına çıkan bağlantıları '
                  'otomatik izleyemez. Bağlantı hedefini doğrudan seçin.',
            );
          }
          final targetPath = request.targetPaths[sourceIndex];
          final expectations = <FileVerificationExpectation>[];
          if (root.isDirectory) {
            for (final item in inventory.items.where(
              (item) => item.type != FileTreeEntryType.directory,
            )) {
              expectations.add(
                FileVerificationExpectation(
                  sourceProvider: provider,
                  sourcePath: item.sourcePath,
                  targetProvider: provider,
                  targetPath: provider.joinPath(targetPath, item.relativePath),
                  expectedSize: item.size,
                ),
              );
            }
          } else {
            expectations.add(
              FileVerificationExpectation(
                sourceProvider: provider,
                sourcePath: inventorySourcePath,
                targetProvider: provider,
                targetPath: targetPath,
                expectedSize: root.size,
              ),
            );
          }
          final prepared = await _verification.prepareSources(expectations);
          expectedFiles += prepared.length;
          plans.add(
            _ElevatedSourcePlan(
              root: root,
              inventory: inventory,
              preparedFiles: prepared,
              targetPath: targetPath,
            ),
          );
        }
      }

      final targets = <String>[];
      if (request.operation == PermissionRecoveryOperation.copy ||
          request.operation == PermissionRecoveryOperation.move) {
        targets.addAll(plans.map((plan) => plan.targetPath));
      }
      final nativeOperation =
          request.operation == PermissionRecoveryOperation.move
          ? PermissionRecoveryOperation.copy.name
          : request.operation.name;
      final nativeCompleted = await _channel
          .invokeMethod<bool>('execute', <String, Object?>{
            'operation': nativeOperation,
            'sources': executionSourcePaths,
            'targets': targets,
          });
      if (nativeCompleted != true) {
        return ElevatedOperationResult(
          completed: false,
          verifiedFiles: 0,
          expectedFiles: expectedFiles,
          error:
              'Sistem yetkilendirmesi iptal edildi veya işlem başarısız oldu.',
        );
      }

      if (request.operation == PermissionRecoveryOperation.delete) {
        for (final path in request.sourcePaths) {
          if (await provider.exists(path)) {
            return ElevatedOperationResult(
              completed: false,
              verifiedFiles: 0,
              expectedFiles: request.sourcePaths.length,
              error: 'Silme doğrulaması başarısız: $path hâlâ mevcut.',
            );
          }
        }
        return ElevatedOperationResult(
          completed: true,
          verifiedFiles: request.sourcePaths.length,
          expectedFiles: request.sourcePaths.length,
        );
      }
      if (request.operation == PermissionRecoveryOperation.mkdir) {
        for (final path in request.sourcePaths) {
          final entry = await provider.stat(path);
          if (!entry.isDirectory) {
            return ElevatedOperationResult(
              completed: false,
              verifiedFiles: 0,
              expectedFiles: request.sourcePaths.length,
              error: 'Klasör doğrulaması başarısız: $path klasör değil.',
            );
          }
        }
        return ElevatedOperationResult(
          completed: true,
          verifiedFiles: request.sourcePaths.length,
          expectedFiles: request.sourcePaths.length,
        );
      }

      var verifiedFiles = 0;
      for (final plan in plans) {
        final report = await _verification.verifyEntryTree(
          targetProvider: provider,
          targetRootPath: plan.targetPath,
          expectedRootIsDirectory: plan.root.isDirectory,
          expectedItems: plan.inventory.items,
          preparedFiles: plan.preparedFiles,
        );
        if (!report.isVerified) {
          return ElevatedOperationResult(
            completed: false,
            verifiedFiles: verifiedFiles + report.verifiedFiles,
            expectedFiles: expectedFiles,
            error:
                'Yetkili işlem sonrası mantıksal dosya sayısı doğrulaması başarısız: '
                '${report.failures.map((failure) => failure.reason).join('; ')}',
          );
        }
        verifiedFiles += report.verifiedFiles;
      }
      if (request.operation == PermissionRecoveryOperation.move) {
        final deleted = await _channel
            .invokeMethod<bool>('execute', <String, Object?>{
              'operation': PermissionRecoveryOperation.delete.name,
              'sources': request.sourcePaths,
              'targets': const <String>[],
            });
        if (deleted != true) {
          return ElevatedOperationResult(
            completed: false,
            verifiedFiles: verifiedFiles,
            expectedFiles: expectedFiles,
            error:
                'Hedef doğrulandı ancak kaynak silme yetkisi verilmedi; '
                'kaynak korunuyor.',
          );
        }
        for (final originalSourcePath in request.sourcePaths) {
          if (await provider.exists(originalSourcePath)) {
            return ElevatedOperationResult(
              completed: false,
              verifiedFiles: verifiedFiles,
              expectedFiles: expectedFiles,
              error: 'Taşıma doğrulaması başarısız: kaynak hâlâ mevcut.',
            );
          }
        }
      }
      return ElevatedOperationResult(
        completed: true,
        verifiedFiles: verifiedFiles,
        expectedFiles: expectedFiles,
      );
    } finally {
      final directory = stagingDirectory;
      if (directory != null && await directory.exists()) {
        try {
          await directory.delete(recursive: true);
        } catch (_) {
          try {
            await _channel.invokeMethod<bool>('execute', <String, Object?>{
              'operation': PermissionRecoveryOperation.delete.name,
              'sources': [directory.path],
              'targets': const <String>[],
            });
          } catch (_) {
            // Cleanup failure must never hide the verified operation result.
          }
        }
      }
    }
  }
}
