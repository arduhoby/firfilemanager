import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/icons/item_icons.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../core/storage/storage_provider.dart';
import '../../core/storage/storage_provider_service.dart';
import '../../core/platform/volume_service.dart';
import '../../core/settings/recent_service.dart';
import '../../core/settings/settings_provider.dart';
import '../connections/connection_repository.dart';
import '../connections/connection_dialog.dart';
import '../file_operations/file_operations_state.dart';
import '../file_operations/file_open_service.dart';
import '../settings/item_icon_picker_dialog.dart';
import 'panel_controller.dart';
import '../../widgets/cascade_menu/cascade_menu.dart';

/// A bar showing available local drives/mounts and active cloud/network connections.
class PanelDriveBar extends ConsumerStatefulWidget {
  const PanelDriveBar({required this.side, super.key});

  final PanelId side;

  @override
  ConsumerState<PanelDriveBar> createState() => _PanelDriveBarState();
}

class _PanelDriveBarState extends ConsumerState<PanelDriveBar> {
  List<_DriveItem> _localDrives = [];

  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _loadLocalDrives();
    _refreshTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted) _loadLocalDrives();
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  /// Paths of the file systems actually mounted right now.
  ///
  /// `/Volumes` also contains plain folders and leftover mount points; listing
  /// it is not the same as listing drives.
  Set<String> _mountedVolumePaths() {
    final paths = <String>{};
    try {
      final result = Process.runSync('/sbin/mount', const <String>[]);
      if (result.exitCode != 0) return paths;
      for (final line in (result.stdout as String).split('\n')) {
        final marker = line.indexOf(' on ');
        if (marker < 0) continue;
        final rest = line.substring(marker + 4);
        final end = rest.indexOf(' (');
        if (end < 0) continue;
        final path = rest.substring(0, end);
        if (path.startsWith('/Volumes/')) paths.add(path);
      }
    } on Object catch (error) {
      debugPrint('Could not read mounted volumes: $error');
    }
    return paths;
  }

  Future<void> _loadLocalDrives() async {
    final drives = <_DriveItem>[];

    // Default home directory
    final localProvider = ref.read(localStorageProviderProvider);
    final homePath = await localProvider.homePath;

    drives.add(
      _DriveItem(
        id: 'local',
        path: homePath,
        name: 'Home',
        icon: ItemIconDefaults.home,
        isLocal: true,
      ),
    );

    // Platform specific mounts
    try {
      if (Platform.isMacOS) {
        // Only real, mounted file systems are drives. The old scan listed every
        // directory under /Volumes, so a mounted disk image showed up as a
        // second "FirFileManager" drive that could not be ejected.
        final mounts = _mountedVolumePaths();
        final volumes = Directory('/Volumes');
        if (volumes.existsSync()) {
          final seenPaths = drives.map((drive) => drive.path).toSet();
          for (final entity in volumes.listSync()) {
            // A link under /Volumes is not another drive: "Macintosh HD" points
            // at "/" and the DMG mounts macOS creates point at themselves. They
            // used to show up as extra, identical-looking disk icons.
            if (Link(entity.path).existsSync()) continue;
            if (entity is! Directory) continue;
            // Not a mount point at all (a plain folder such as /Volumes/public
            // on this machine): the user cannot eject it, so it is not a drive.
            if (!mounts.contains(entity.path)) continue;
            final name = entity.path.split('/').last;
            // Akıllı filtre: gizli, sanal ve geçici sürücüleri gizle.
            // `dmg.xxxx` volumes are left behind by disk images and are not
            // real drives the user can browse meaningfully.
            if (name.startsWith('.') ||
                name.startsWith('com.apple.') ||
                name.startsWith('dmg.') ||
                name == 'Recovery' ||
                name == 'VM' ||
                name == 'Preboot' ||
                name == 'Update') {
              continue;
            }
            String displayName = name;
            if (name == 'Macintosh HD') displayName = 'AnaDisk';
            // The same location must not appear twice in the bar.
            if (!seenPaths.add(entity.path)) continue;

            drives.add(
              _DriveItem(
                id: 'local',
                path: entity.path,
                name: displayName,
                icon: ItemIconDefaults.volume,
                isLocal: true,
              ),
            );
          }
        }
      } else if (Platform.isLinux) {
        for (final baseDir in ['/media', '/mnt']) {
          final dir = Directory(baseDir);
          if (dir.existsSync()) {
            for (final userDir in dir.listSync().whereType<Directory>()) {
              if (baseDir == '/media') {
                for (final mount in userDir.listSync().whereType<Directory>()) {
                  drives.add(
                    _DriveItem(
                      id: 'local',
                      path: mount.path,
                      name: mount.path.split('/').last,
                      icon: ItemIconDefaults.volume,
                      isLocal: true,
                    ),
                  );
                }
              } else {
                drives.add(
                  _DriveItem(
                    id: 'local',
                    path: userDir.path,
                    name: userDir.path.split('/').last,
                    icon: ItemIconDefaults.volume,
                    isLocal: true,
                  ),
                );
              }
            }
          }
        }
        // Root
        drives.add(
          _DriveItem(
            id: 'local',
            path: '/',
            name: 'Root',
            icon: ItemIconDefaults.computer,
            isLocal: true,
          ),
        );
      } else if (Platform.isWindows) {
        for (var i = 67; i <= 90; i++) {
          // C to Z
          final letter = String.fromCharCode(i);
          final path = '$letter:\\';
          if (Directory(path).existsSync()) {
            drives.add(
              _DriveItem(
                id: 'local',
                path: path,
                name: '$letter:',
                icon: ItemIconDefaults.volume,
                isLocal: true,
              ),
            );
          }
        }
      }
    } catch (e) {
      debugPrint('Failed to load local drives: $e');
    }

    if (mounted) {
      setState(() {
        _localDrives = drives;
      });
    }
  }

  String _formatName(String name) {
    if (name.length <= 10) return name;
    return '${name.substring(0, 8)}..';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final registry = ref.watch(storageProviderRegistryProvider);
    final connections = ref.watch(connectionRepositoryProvider);
    final activeState = ref.watch(panelStateProvider(widget.side));
    final settings = ref.watch(settingsProvider);

    final currentProviderId = activeState.activeTab.providerId;
    final currentPath = activeState.activeTab.currentPath;

    final allItems = <_DriveItem>[..._localDrives];

    // Add remote connections (both active and saved)
    for (final profile in connections) {
      final provider = registry[profile.id];
      final isConn = provider != null && provider.isConnected;
      allItems.add(
        _DriveItem(
          id: profile.id,
          path: '/',
          name: profile.name,
          icon: ItemIconDefaults.connection(profile.type),
          color: ItemIconDefaults.connectionColor(
            profile.type,
            theme.colorScheme,
          ),
          disabled: !isConn,
          isLocal: false,
        ),
      );
    }

    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.2),
        border: Border(
          bottom: BorderSide(color: theme.dividerColor.withValues(alpha: 0.4)),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: allItems.length,
              itemBuilder: (context, index) {
                final item = allItems[index];
                // Check if active
                final isSelected =
                    item.id == currentProviderId &&
                    (item.isLocal ? currentPath.startsWith(item.path) : true);
                final displayMode = settings.driveDisplayMode;
                final showIcon = displayMode != DriveDisplayMode.labelOnly;
                final showLabel = displayMode != DriveDisplayMode.iconOnly;
                final width = switch (displayMode) {
                  DriveDisplayMode.iconOnly => 34.0,
                  DriveDisplayMode.iconAndLabel => 68.0,
                  DriveDisplayMode.labelOnly => 56.0,
                };
                final resolvedIcon = resolveItemIcon(
                  settings.itemIcons,
                  item.isLocal
                      ? ItemIconKeys.local(item.path)
                      : ItemIconKeys.connection(item.id),
                  fallback: item.icon,
                  fallbackColor:
                      item.color ?? theme.colorScheme.onSurfaceVariant,
                );
                final foregroundColor = isSelected
                    ? theme.colorScheme.onPrimaryContainer
                    : (item.disabled
                          ? theme.disabledColor
                          : resolvedIcon.color);

                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.5),
                  child: Tooltip(
                    message: item.isLocal
                        ? '${item.name} — ${item.path}'
                        : item.name,
                    waitDuration: const Duration(milliseconds: 450),
                    child: Material(
                      color: isSelected
                          ? theme.colorScheme.primaryContainer.withValues(
                              alpha: 0.4,
                            )
                          : Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(5),
                        side: BorderSide(
                          color: isSelected
                              ? theme.colorScheme.primary
                              : Colors.transparent,
                          width: 1.5,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () async {
                          if (item.isLocal) {
                            await ref
                                .read(panelControllerProvider.notifier)
                                .navigate(
                                  widget.side,
                                  item.path,
                                  providerId: 'local',
                                );
                            if (!mounted) return;
                          } else {
                            try {
                              final profile = connections.firstWhere(
                                (p) => p.id == item.id,
                              );
                              final repo = ref.read(
                                connectionRepositoryProvider.notifier,
                              );
                              final password = await repo.getPassword(
                                profile.id,
                              );
                              final privateKey = await repo.getPrivateKey(
                                profile.id,
                              );
                              final clientId = await repo.getClientId(
                                profile.id,
                              );
                              final clientSecret = await repo.getClientSecret(
                                profile.id,
                              );

                              final provider = await ref
                                  .read(
                                    storageProviderRegistryProvider.notifier,
                                  )
                                  .getOrCreate(
                                    profile,
                                    password: password,
                                    privateKey: privateKey,
                                    clientId: clientId,
                                    clientSecret: clientSecret,
                                  );
                              final homePath = await provider.homePath;
                              if (!mounted) return;
                              await ref
                                  .read(panelControllerProvider.notifier)
                                  .navigate(
                                    widget.side,
                                    homePath,
                                    providerId: item.id,
                                  );
                              if (!mounted) return;
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Bağlantı hatası: $e'),
                                  ),
                                );
                              }
                            }
                          }
                        },
                        onLongPress: item.isLocal
                            ? () {
                                final RenderBox box =
                                    context.findRenderObject() as RenderBox;
                                final offset = box.localToGlobal(Offset.zero);
                                _showLocalDriveContextMenu(
                                  context,
                                  offset,
                                  item,
                                );
                              }
                            : () {
                                final RenderBox box =
                                    context.findRenderObject() as RenderBox;
                                final offset = box.localToGlobal(Offset.zero);
                                _showDriveContextMenu(context, offset, item);
                              },
                        onSecondaryTapDown: item.isLocal
                            ? (details) {
                                _showLocalDriveContextMenu(
                                  context,
                                  details.globalPosition,
                                  item,
                                );
                              }
                            : (details) {
                                _showDriveContextMenu(
                                  context,
                                  details.globalPosition,
                                  item,
                                );
                              },
                        child: SizedBox(
                          width: width,
                          child: Center(
                            child: showIcon && showLabel
                                ? Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        resolvedIcon.icon,
                                        size: 15,
                                        color: foregroundColor,
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          _formatName(item.name),
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: foregroundColor,
                                                fontWeight: isSelected
                                                    ? FontWeight.w600
                                                    : FontWeight.normal,
                                                fontSize: 9,
                                              ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  )
                                : showIcon
                                ? Icon(
                                    resolvedIcon.icon,
                                    size: 16,
                                    color: foregroundColor,
                                  )
                                : Text(
                                    _formatName(item.name),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: foregroundColor,
                                      fontWeight: isSelected
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                      fontSize: 9,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          // Disk Space Indicator (also shown in status bar now, but kept here for now or we can remove it from here)
          // Removing from here to avoid duplication. It will be moved to the status bar.
          // Add Connection Button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2.0),
            child: IconButton(
              icon: const Icon(Icons.add_link, size: 16),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              splashRadius: 12,
              onPressed: () => showDialog(
                context: context,
                builder: (_) => const ConnectionDialog(),
              ),
              tooltip: 'Yeni Bağlantı Ekle',
            ),
          ),
          // Recents Button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2.0),
            child: Builder(
              builder: (context) {
                return IconButton(
                  icon: const Icon(Icons.history, size: 16),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  splashRadius: 12,
                  onPressed: () => _showRecentsMenu(context, theme),
                  tooltip: 'Son Kullanılanlar',
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _showDriveContextMenu(
    BuildContext context,
    Offset globalPosition,
    _DriveItem item,
  ) {
    final connections = ref.read(connectionRepositoryProvider);
    final profile = connections.where((p) => p.id == item.id).firstOrNull;
    if (profile == null) return;

    final registry = ref.read(storageProviderRegistryProvider);
    final provider = registry[item.id];
    final isConnected = provider != null && provider.isConnected;

    unawaited(
      showMenu<String>(
        context: context,
        position: RelativeRect.fromLTRB(
          globalPosition.dx,
          globalPosition.dy,
          globalPosition.dx + 1,
          globalPosition.dy + 1,
        ),
        items: [
          if (isConnected)
            const PopupMenuItem(
              value: 'disconnect',
              child: Row(
                children: [
                  Icon(Icons.link_off, size: 18),
                  SizedBox(width: 8),
                  Text('Bağlantıyı Kes'),
                ],
              ),
            ),
          const PopupMenuItem(
            value: 'edit',
            child: Row(
              children: [
                Icon(Icons.edit, size: 18),
                SizedBox(width: 8),
                Text('Düzenle'),
              ],
            ),
          ),
          PopupMenuItem(
            value: 'icon',
            child: Row(
              children: [
                const Icon(Icons.palette_outlined, size: 18),
                const SizedBox(width: 8),
                Text(AppLocalizations.of(context)!.itemIconChangeAction),
              ],
            ),
          ),
          const PopupMenuItem(
            value: 'delete',
            child: Row(
              children: [
                Icon(Icons.delete_outline, color: Colors.red, size: 18),
                SizedBox(width: 8),
                Text(
                  'Bağlantıyı Sil / Kaldır',
                  style: TextStyle(color: Colors.red),
                ),
              ],
            ),
          ),
        ],
      ).then((value) async {
        if (value == null) return;
        if (!context.mounted) return;
        if (value == 'disconnect') {
          await ref
              .read(storageProviderRegistryProvider.notifier)
              .unregister(profile.id);
          if (!context.mounted) return;
          setState(() {});
        } else if (value == 'edit') {
          if (!context.mounted) return;
          await showDialog(
            context: context,
            builder: (_) => ConnectionDialog(existingProfile: profile),
          );
        } else if (value == 'icon') {
          await changeItemIcon(
            context,
            ref,
            key: ItemIconKeys.connection(profile.id),
            itemName: profile.name,
            defaultIcon: ItemIconDefaults.connection(profile.type),
            defaultColor: ItemIconDefaults.connectionColor(
              profile.type,
              Theme.of(context).colorScheme,
            ),
          );
        } else if (value == 'delete') {
          if (!context.mounted) return;
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (_) => AlertDialog(
              title: const Text('Bağlantıyı Kaldır'),
              content: Text(
                '"${profile.name}" bağlantısını kaldırmak istediğinize emin misiniz?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('İptal'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Colors.red),
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Kaldır'),
                ),
              ],
            ),
          );
          if (confirmed == true) {
            await ref
                .read(connectionRepositoryProvider.notifier)
                .deleteConnection(profile.id);
            await ref
                .read(storageProviderRegistryProvider.notifier)
                .unregister(profile.id);

            if (!mounted) return;
            final activeState = ref.read(panelStateProvider(widget.side));
            if (activeState.activeTab.providerId == profile.id) {
              final localProvider = ref.read(localStorageProviderProvider);
              final homePath = await localProvider.homePath;
              if (!mounted) return;
              await ref
                  .read(panelControllerProvider.notifier)
                  .navigate(widget.side, homePath, providerId: 'local');
            }
          }
        }
      }),
    );
  }

  void _showLocalDriveContextMenu(
    BuildContext context,
    Offset globalPosition,
    _DriveItem item,
  ) {
    final canEject = VolumeService.canEject(item.path);

    unawaited(
      showMenu<String>(
        context: context,
        position: RelativeRect.fromLTRB(
          globalPosition.dx,
          globalPosition.dy,
          globalPosition.dx + 1,
          globalPosition.dy + 1,
        ),
        items: [
          PopupMenuItem(
            value: 'icon',
            child: Row(
              children: [
                const Icon(Icons.palette_outlined, size: 18),
                const SizedBox(width: 8),
                Text(AppLocalizations.of(context)!.itemIconChangeAction),
              ],
            ),
          ),
          if (canEject)
            const PopupMenuItem(
              value: 'eject',
              child: Row(
                children: [
                  Icon(Icons.eject, size: 18),
                  SizedBox(width: 8),
                  Text('Eject / Unmount'),
                ],
              ),
            ),
        ],
      ).then((value) async {
        if (value == 'icon' && context.mounted) {
          await changeItemIcon(
            context,
            ref,
            key: ItemIconKeys.local(item.path),
            itemName: item.name,
            defaultIcon: item.icon,
            defaultColor: Theme.of(context).colorScheme.onSurfaceVariant,
          );
          return;
        }
        if (value != 'eject' || !context.mounted) return;
        final result = await VolumeService.eject(item.path);
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.ok
                  ? '${item.name} çıkarıldı.'
                  : 'Çıkarma başarısız: ${result.message}',
            ),
            backgroundColor: result.ok
                ? null
                : Theme.of(context).colorScheme.error,
          ),
        );
        if (result.ok) await _loadLocalDrives();
      }),
    );
  }

  void _showRecentsMenu(BuildContext context, ThemeData theme) {
    final recentState = ref.read(recentServiceProvider);

    final items = <CascadeMenuItem>[
      CascadeMenuItem(
        value: 'header_folders',
        label: 'Son Klasörler',
        icon: Icons.folder,
        children: recentState.recentFolders
            .map(
              (path) => CascadeMenuItem(
                value: 'folder_$path',
                label: path.split('/').last.isEmpty
                    ? path
                    : path.split('/').last,
                icon: Icons.folder_open,
              ),
            )
            .toList(),
      ),
      CascadeMenuItem(
        value: 'header_files',
        label: 'Son Dosyalar',
        icon: Icons.insert_drive_file,
        children: recentState.recentFiles
            .map(
              (path) => CascadeMenuItem(
                value: 'file_$path',
                label: path.split('/').last,
                icon: Icons.file_present,
              ),
            )
            .toList(),
      ),
    ];

    final RenderBox button = context.findRenderObject() as RenderBox;
    final position = button.localToGlobal(Offset(0, button.size.height));

    showCascadeMenu(context: context, position: position, items: items).then((
      value,
    ) {
      if (value == null) return;
      if (value.startsWith('folder_')) {
        final path = value.substring('folder_'.length);
        ref
            .read(panelControllerProvider.notifier)
            .navigate(widget.side, path, providerId: 'local');
      } else if (value.startsWith('file_')) {
        final path = value.substring('file_'.length);
        ref.read(fileOpenServiceProvider.notifier).openWithDefault(path);
      }
    });
  }
}

class _DriveItem {
  final String id;
  final String path;
  final String name;
  final ItemIconOption icon;
  final Color? color;
  final bool disabled;
  final bool isLocal;

  const _DriveItem({
    required this.id,
    required this.path,
    required this.name,
    required this.icon,
    this.color,
    this.disabled = false,
    required this.isLocal,
  });
}

class DiskSpaceIndicator extends ConsumerStatefulWidget {
  final String providerId;
  final String path;

  const DiskSpaceIndicator({required this.providerId, required this.path});

  @override
  ConsumerState<DiskSpaceIndicator> createState() => _DiskSpaceIndicatorState();
}

class _DiskSpaceIndicatorState extends ConsumerState<DiskSpaceIndicator> {
  DiskSpaceInfo? _info;
  bool _isLoading = false;
  String _lastPath = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _fetchSpace();
  }

  @override
  void didUpdateWidget(covariant DiskSpaceIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.providerId != widget.providerId ||
        oldWidget.path != widget.path) {
      _fetchSpace();
    }
  }

  Future<void> _fetchSpace() async {
    if (widget.providerId.isEmpty || widget.path.isEmpty) return;
    if (_lastPath == widget.path && _info != null) return;

    setState(() {
      _isLoading = true;
    });

    try {
      final registry = ref.read(storageProviderRegistryProvider);
      final provider = widget.providerId == 'local'
          ? ref.read(localStorageProviderProvider)
          : registry[widget.providerId];

      if (provider != null) {
        final info = await provider.getDiskSpaceInfo(widget.path);
        if (mounted) {
          setState(() {
            _info = info;
            _lastPath = widget.path;
            _isLoading = false;
          });
        }
      } else {
        if (mounted) setState(() => _isLoading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const suffixes = ['B', 'KB', 'MB', 'GB', 'TB'];
    var i = 0;
    double size = bytes.toDouble();
    while (size > 1024 && i < suffixes.length - 1) {
      size /= 1024;
      i++;
    }
    if (i == 0) return '${size.toInt()} ${suffixes[i]}';
    return '${size.toStringAsFixed(1)} ${suffixes[i]}';
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 8.0),
        child: SizedBox(
          width: 12,
          height: 12,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    if (_info == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final percent = _info!.totalBytes > 0
        ? (_info!.usedBytes / _info!.totalBytes).clamp(0.0, 1.0)
        : 0.0;

    Color progressColor = theme.colorScheme.primary;
    if (percent > 0.9) {
      progressColor = theme.colorScheme.error;
    } else if (percent > 0.75) {
      progressColor = Colors.orange;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8.0),
      child: Tooltip(
        message:
            'Kullanılan: ${_formatBytes(_info!.usedBytes)}\nToplam: ${_formatBytes(_info!.totalBytes)}',
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 40,
              height: 4,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: percent,
                  backgroundColor: theme.colorScheme.onSurface.withOpacity(0.1),
                  valueColor: AlwaysStoppedAnimation<Color>(progressColor),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '${_formatBytes(_info!.totalBytes)} / ${_formatBytes(_info!.freeBytes)} boş',
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 9.5,
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
