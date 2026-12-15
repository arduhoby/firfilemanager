import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_models.dart';
import '../../core/storage/connection_transfer_policy_runtime.dart';
import '../../core/storage/models/connection_profile.dart';
import '../../core/settings/settings_provider.dart';
import '../connections/connection_repository.dart';

/// Per-connection remote transfer settings.
///
/// [ConnectionTransferPolicyRuntime] is the single owner for these policies:
/// this UI only reads and writes through it, so a saved setting also affects an
/// already-connected provider's next transfer.
class ConnectionTransferPolicySection extends ConsumerStatefulWidget {
  const ConnectionTransferPolicySection({super.key});

  @override
  ConsumerState<ConnectionTransferPolicySection> createState() =>
      _ConnectionTransferPolicySectionState();
}

class _ConnectionTransferPolicySectionState
    extends ConsumerState<ConnectionTransferPolicySection> {
  final _runtime = ConnectionTransferPolicyRuntime.instance;
  final _policies = <String, ConnectionTransferPolicy>{};
  final _loadingIds = <String>{};
  final _controllers = <String, TextEditingController>{};
  final _saveChains = <String, Future<void>>{};
  final _saveErrors = <String, Object>{};
  final _localPartSizeController = TextEditingController(text: '95');

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _localPartSizeController.dispose();
    super.dispose();
  }

  void _ensurePolicies(List<ConnectionProfile> profiles) {
    for (final profile in profiles) {
      if (_policies.containsKey(profile.id) || _loadingIds.contains(profile.id)) {
        continue;
      }
      unawaited(_loadPolicy(profile.id));
    }
  }

  Future<void> _loadPolicy(String connectionId) async {
    _loadingIds.add(connectionId);
    try {
      await _runtime.ensureLoaded(connectionId);
      final policy = _runtime.forConnection(connectionId);
      if (!mounted) return;
      setState(() {
        _policies[connectionId] = policy;
        _controllers.putIfAbsent(
          connectionId,
          () => TextEditingController(text: policy.partSizeMb.toString()),
        );
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _saveErrors[connectionId] = error);
    } finally {
      _loadingIds.remove(connectionId);
    }
  }

  Future<void> _save(ConnectionTransferPolicy policy) async {
    if (!mounted) return;
    setState(() {
      _policies[policy.connectionId] = policy;
      _saveErrors.remove(policy.connectionId);
    });

    // Preserve write order when a user types, so an earlier value can never
    // finish after the most recent valid value and overwrite it in SQLite.
    final previous = _saveChains[policy.connectionId] ?? Future<void>.value();
    final next = previous.catchError((_) {}).then((_) => _runtime.save(policy));
    _saveChains[policy.connectionId] = next;

    try {
      await next;
    } catch (error) {
      if (!mounted || _policies[policy.connectionId] != policy) return;
      setState(() => _saveErrors[policy.connectionId] = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profiles = ref
        .watch(connectionRepositoryProvider)
        .where((profile) => profile.type != ConnectionType.local)
        .toList();
    _ensurePolicies(profiles);

    final settings = ref.watch(settingsProvider);
    if (_localPartSizeController.text == '95' && settings.filePartSizeMb != 95) {
      _localPartSizeController.text = settings.filePartSizeMb.toString();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Uzak bağlantı parçalama',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 2),
        Text(
          'Varsayılan kapalıdır. Sunucu büyük dosyayı reddederse bu bağlantı için açın.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 6),
        ListTile(
          dense: true,
          visualDensity: VisualDensity.compact,
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.computer_outlined, size: 18),
          title: const Text('Yerel parçalama boyutu'),
          subtitle: const Text('Yerel dosya parçalama ve birleştirmede kullanılır.'),
          trailing: SizedBox(
            width: 86,
            child: TextField(
              controller: _localPartSizeController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(isDense: true, suffixText: 'MB'),
              onChanged: (value) {
                final size = int.tryParse(value);
                if (size != null && size >= 1 && size <= 99) {
                  ref.read(settingsProvider.notifier).setFilePartSizeMb(size);
                }
              },
            ),
          ),
        ),
        for (final profile in profiles) _buildProfile(context, profile),
      ],
    );
  }

  Widget _buildProfile(BuildContext context, ConnectionProfile profile) {
    final policy = _policies[profile.id];
    if (policy == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))),
      );
    }

    final controller = _controllers.putIfAbsent(
      profile.id,
      () => TextEditingController(text: policy.partSizeMb.toString()),
    );
    final saveError = _saveErrors[profile.id];
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: theme.dividerColor.withValues(alpha: 0.5)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 5, 8, 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(_iconFor(profile.type), size: 18),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      profile.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(_labelFor(profile.type), style: theme.textTheme.labelSmall),
                  const SizedBox(width: 4),
                  Switch.adaptive(
                    value: policy.splittingEnabled,
                    onChanged: (enabled) => _save(
                      policy.copyWith(
                        splittingEnabled: enabled,
                        updatedAt: DateTime.now(),
                      ),
                    ),
                  ),
                ],
              ),
              AnimatedCrossFade(
                duration: const Duration(milliseconds: 150),
                crossFadeState: policy.splittingEnabled
                    ? CrossFadeState.showSecond
                    : CrossFadeState.showFirst,
                firstChild: const SizedBox(width: double.infinity),
                secondChild: Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Row(
                    children: [
                      const Text('Parça boyutu'),
                      const Spacer(),
                      SizedBox(
                        width: 90,
                        child: TextField(
                          controller: controller,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            isDense: true,
                            suffixText: 'MB',
                            helperText: '1–99',
                          ),
                          onChanged: (value) {
                            final size = int.tryParse(value);
                            if (size == null ||
                                size < ConnectionTransferPolicy.minPartSizeMb ||
                                size > ConnectionTransferPolicy.maxPartSizeMb) {
                              return;
                            }
                            _save(
                              policy.copyWith(
                                partSizeMb: size,
                                updatedAt: DateTime.now(),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (policy.lastSizeLimitError case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Son boyut sınırı: $error',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              if (saveError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Ayar kaydedilemedi: $saveError',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _iconFor(ConnectionType type) => switch (type) {
    ConnectionType.sftp => Icons.lock_outline,
    ConnectionType.ftp || ConnectionType.ftps => Icons.language_outlined,
    ConnectionType.webdav || ConnectionType.nextcloud => Icons.cloud_outlined,
    ConnectionType.smb => Icons.lan_outlined,
    ConnectionType.gdrive => Icons.add_to_drive_outlined,
    ConnectionType.dropbox => Icons.inventory_2_outlined,
    ConnectionType.onedrive => Icons.cloud_queue_outlined,
    ConnectionType.local => Icons.folder_outlined,
  };

  String _labelFor(ConnectionType type) => switch (type) {
    ConnectionType.sftp => 'SFTP',
    ConnectionType.ftp => 'FTP',
    ConnectionType.ftps => 'FTPS',
    ConnectionType.webdav => 'WebDAV',
    ConnectionType.smb => 'SMB',
    ConnectionType.gdrive => 'Google Drive',
    ConnectionType.dropbox => 'Dropbox',
    ConnectionType.onedrive => 'OneDrive',
    ConnectionType.nextcloud => 'Nextcloud',
    ConnectionType.local => 'Yerel',
  };
}
