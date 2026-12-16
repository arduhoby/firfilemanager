import 'dart:async';
import 'dart:io';

import '../models/file_entry.dart';
import '../models/transfer_progress.dart';
import '../providers/local_provider.dart';
import '../storage_provider.dart';
import 'file_tree_inventory.dart';


/// Canonical owner of provider-backed file-tree discovery and content manifests.
///
/// Panel visibility never affects this service: dotfiles and Windows Hidden
/// entries are always included. Copy, move, archive, sync, properties and the
/// panel command bar must reuse this service instead of walking directories.
class FileTreeInventoryService {
  const FileTreeInventoryService();

  Future<FileTreeInventory> scan(
    StorageProvider provider,
    String rootPath, {
    FileTreeInventoryOptions options = const FileTreeInventoryOptions(),
    CancelToken? cancelToken,
    void Function(FileTreeInventoryProgress progress)? onProgress,
    void Function(FileTreeInventoryItem item)? onItem,
  }) async {
    final startedAt = DateTime.now();
    final root = provider.normalizePath(rootPath);

    final items = <FileTreeInventoryItem>[];
    final issues = <FileTreeInventoryIssue>[];
    final skipped = <FileTreeInventorySkip>[];
    // This is intentionally an active recursion stack, not a global
    // visited-set. Two visible links may legitimately resolve to the same
    // external directory and both must be represented in the manifest; only
    // re-entering a directory already on the current branch is a cycle.
    final activeDirectories = <String>{};
    var limitReported = false;
    var cancellationReported = false;
    var scannedPath = root;
    var discoveredFiles = 0;
    var discoveredDirectories = 0;
    var discoveredBytes = 0;

    void publishProgress() {
      if (onProgress == null) return;
      onProgress(
        FileTreeInventoryProgress(
          currentPath: scannedPath,
          entriesDiscovered: items.length,
          filesDiscovered: discoveredFiles,
          directoriesDiscovered: discoveredDirectories,
          bytesDiscovered: discoveredBytes,
          elapsed: DateTime.now().difference(startedAt),
        ),
      );
    }

    // A slow remote list/stat call must not leave the UI looking frozen. The
    // heartbeat reports the last path and current discovered totals while the
    // awaited provider operation is in flight.
    final heartbeat = Timer.periodic(const Duration(milliseconds: 350), (_) {
      publishProgress();
    });

    String relative(String providerPath) {
      final normalizedRoot = root.replaceAll('\\', '/');
      final normalizedPath = provider
          .normalizePath(providerPath)
          .replaceAll('\\', '/');
      if (normalizedPath == normalizedRoot) return '';
      final rootPrefix = normalizedRoot.endsWith('/')
          ? normalizedRoot
          : '$normalizedRoot/';
      if (!normalizedPath.startsWith(rootPrefix)) return normalizedPath;
      return normalizedPath.substring(rootPrefix.length);
    }

    void report(
      String logicalPath,
      FileTreeInventoryIssueType type,
      Object error,
    ) {
      issues.add(
        FileTreeInventoryIssue(
          relativePath: relative(logicalPath),
          type: type,
          message: error.toString().split('\n').first,
          errorCode: switch (error) {
            final FileSystemException exception => exception.osError?.errorCode,
            final StorageException exception
                when exception.cause is FileSystemException =>
              (exception.cause as FileSystemException).osError?.errorCode,
            final StorageException exception
                when exception.code == StorageException.accessDenied =>
              Platform.isWindows ? 5 : 13,
            _ => null,
          },
        ),
      );
    }

    void addItem(FileTreeInventoryItem item) {
      items.add(item);
      if (item.type == FileTreeEntryType.file) {
        discoveredFiles++;
        discoveredBytes += item.size;
      } else if (item.type == FileTreeEntryType.directory) {
        discoveredDirectories++;
      }
      // Streaming consumers (copy planning) act on each item the moment it is
      // discovered instead of waiting for the whole tree walk to finish.
      if (onItem != null) {
        try {
          onItem(item);
        } catch (error) {
          report(item.sourcePath, FileTreeInventoryIssueType.unreadable, error);
        }
      }
    }

    bool canAdd(String logicalPath) {
      if (cancelToken?.isCancelled ?? false) {
        if (!cancellationReported) {
          cancellationReported = true;
          report(
            logicalPath,
            FileTreeInventoryIssueType.cancelled,
            StateError('Inventory scan was cancelled'),
          );
        }
        return false;
      }
      if (items.length < options.maxEntries) return true;
      if (!limitReported) {
        limitReported = true;
        report(
          logicalPath,
          FileTreeInventoryIssueType.scanLimitExceeded,
          StateError('Inventory exceeded ${options.maxEntries} entries'),
        );
      }
      return false;
    }

    Future<void> visitFile(
      FileEntry entry, {
      required String logicalRelativePath,
      String? linkTarget,
      String? resolvedTargetIdentity,
    }) async {
      if (!canAdd(entry.path)) return;
      scannedPath = entry.path;
      if (provider is LocalProvider) {
        // A Unix socket or named pipe lists like a file but has no content to
        // read; opening it fails and used to stop the whole copy.
        final type = FileSystemEntity.typeSync(entry.path, followLinks: false);
        if (type == FileSystemEntityType.unixDomainSock ||
            type == FileSystemEntityType.pipe) {
          skipped.add(
            FileTreeInventorySkip(
              relativePath: logicalRelativePath,
              reason: 'özel dosya (soket veya kanal)',
            ),
          );
          return;
        }
      }
      try {
        addItem(
          FileTreeInventoryItem(
            provider: provider,
            sourcePath: entry.path,
            relativePath: logicalRelativePath,
            // Links are resolved before they reach this point. The manifest
            // deliberately holds copied target content, not a link placeholder.
            type: FileTreeEntryType.file,
            size: entry.size,
            modified: entry.modified,
            hidden: entry.hidden || entry.name.startsWith('.'),
            symbolicLinkTarget: linkTarget,
            resolvedTargetIdentity: resolvedTargetIdentity,
          ),
        );
        publishProgress();
      } catch (error) {
        if (cancelToken?.isCancelled ?? false) {
          canAdd(entry.path);
          return;
        }
        report(entry.path, FileTreeInventoryIssueType.unreadable, error);
      }
    }

    Future<void> visitDirectory(
      String currentPath,
      int depth, {
      bool addDirectory = true,
      required String logicalRelativePath,
      String? linkTarget,
      String? resolvedTargetIdentity,
      FileEntry? knownEntry,
    }) async {
      if (depth > options.maxDepth) {
        report(
          currentPath,
          FileTreeInventoryIssueType.scanLimitExceeded,
          StateError('Inventory exceeded ${options.maxDepth} directory levels'),
        );
        return;
      }
      if (!canAdd(currentPath)) return;

      scannedPath = currentPath;
      publishProgress();

      final identity = provider.normalizePath(currentPath);
      if (!activeDirectories.add(identity)) {
        report(
          currentPath,
          FileTreeInventoryIssueType.cycleDetected,
          StateError('Directory was already visited: $identity'),
        );
        return;
      }

      try {
        if (addDirectory) {
          if (!canAdd(currentPath)) return;
          try {
            // Child metadata already came from the parent's list(); a
            // remote stat() per directory doubled the scan's round-trips.
            // Only look the entry up again when the walk started without
            // one (e.g. symlink-resolved roots).
            final entry = knownEntry ?? await provider.stat(currentPath);
            addItem(
              FileTreeInventoryItem(
                provider: provider,
                sourcePath: entry.path,
                relativePath: logicalRelativePath,
                type: FileTreeEntryType.directory,
                size: 0,
                modified: entry.modified,
                hidden: entry.hidden || entry.name.startsWith('.'),
                symbolicLinkTarget: linkTarget,
                resolvedTargetIdentity: resolvedTargetIdentity,
              ),
            );
            publishProgress();
          } catch (error) {
            report(currentPath, FileTreeInventoryIssueType.unreadable, error);
            return;
          }
        }
        final children = await provider.list(
          currentPath,
          const ListOptions(showHidden: true),
        );
        children.sort((left, right) => left.path.compareTo(right.path));

        for (final child in children) {
          if (cancelToken?.isCancelled ?? false) {
            canAdd(child.path);
            return;
          }
          if (items.length >= options.maxEntries) {
            canAdd(child.path);
            return;
          }
          final childRelative = logicalRelativePath.isEmpty
              ? child.name
              : '$logicalRelativePath/${child.name}';
          if (!child.symlink) {
            if (child.isDirectory) {
              await visitDirectory(
                child.path,
                depth + 1,
                logicalRelativePath: childRelative,
                knownEntry: child,
              );
            } else {
              await visitFile(child, logicalRelativePath: childRelative);
            }
            continue;
          }

          if (provider is! LocalProvider) {
            report(
              child.path,
              FileTreeInventoryIssueType.unreadable,
              StateError(
                'Symbolic link cannot be resolved safely by ${provider.displayName}.',
              ),
            );
            continue;
          }

          if (!options.followSymbolicLinks) {
            try {
              final target = await Link(child.path).target();
              addItem(
                FileTreeInventoryItem(
                  provider: provider,
                  sourcePath: child.path,
                  relativePath: childRelative,
                  type: FileTreeEntryType.symbolicLink,
                  size: 0,
                  modified: child.modified,
                  hidden: child.hidden,
                  symbolicLinkTarget: target,
                  resolvedTargetIdentity: null,
                ),
              );
              publishProgress();
            } catch (error) {
              report(child.path, FileTreeInventoryIssueType.brokenLink, error);
            }
            continue;
          }

          try {
            final link = Link(child.path);
            final target = await link.target();
            final resolved = await link.resolveSymbolicLinks();
            final resolvedEntry = await provider.stat(resolved);
            if (resolvedEntry.isDirectory) {
              await visitDirectory(
                resolved,
                depth + 1,
                logicalRelativePath: childRelative,
                linkTarget: target,
                resolvedTargetIdentity: resolved,
                knownEntry: resolvedEntry,
              );
            } else {
              await visitFile(
                resolvedEntry,
                logicalRelativePath: childRelative,
                linkTarget: target,
                resolvedTargetIdentity: resolved,
              );
            }
          } catch (error) {
            report(child.path, FileTreeInventoryIssueType.brokenLink, error);
          }
        }
      } catch (error) {
        report(currentPath, FileTreeInventoryIssueType.unreadable, error);
      } finally {
        activeDirectories.remove(identity);
      }
    }

    try {
      publishProgress();
      final rootEntry = await provider.stat(root);
      if (rootEntry.symlink) {
        if (provider is! LocalProvider) {
          throw StateError(
            'Symbolic link cannot be resolved safely by ${provider.displayName}.',
          );
        }
        final link = Link(root);
        final target = await link.target();
        if (!options.followSymbolicLinks) {
          addItem(
            FileTreeInventoryItem(
              provider: provider,
              sourcePath: root,
              relativePath: '',
              type: FileTreeEntryType.symbolicLink,
              size: 0,
              modified: rootEntry.modified,
              hidden: rootEntry.hidden,
              symbolicLinkTarget: target,
            ),
          );
          publishProgress();
        }
        if (options.followSymbolicLinks) {
          final resolved = await link.resolveSymbolicLinks();
          final resolvedEntry = await provider.stat(resolved);
          if (resolvedEntry.isDirectory) {
            await visitDirectory(
              resolved,
              0,
              addDirectory: false,
              logicalRelativePath: '',
              linkTarget: target,
              resolvedTargetIdentity: resolved,
            );
          } else {
            await visitFile(
              resolvedEntry,
              logicalRelativePath: '',
              linkTarget: target,
              resolvedTargetIdentity: resolved,
            );
          }
        }
      } else if (rootEntry.isDirectory) {
        await visitDirectory(
          root,
          0,
          addDirectory: false,
          logicalRelativePath: '',
        );
      } else {
        await visitFile(rootEntry, logicalRelativePath: '');
      }
    } catch (error) {
      // A failed root lookup is still an incomplete inventory.  Returning an
      // explicit issue lets every caller apply the same no-partial-operation
      // policy instead of each caller having to infer it from an exception.
      report(root, FileTreeInventoryIssueType.unreadable, error);
    } finally {
      heartbeat.cancel();
      publishProgress();
    }

    items.sort(
      (left, right) => left.relativePath.compareTo(right.relativePath),
    );
    return FileTreeInventory(
      rootPath: root,
      items: items,
      issues: issues,
      skipped: skipped,
      startedAt: startedAt,
      completedAt: DateTime.now(),
    );
  }
}
