import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/models/connection_profile.dart';
import '../../l10n/generated/app_localizations.dart' as gen;
import '../connections/connection_dialog.dart';
import '../connections/connection_repository.dart';
import '../connections/network_scanner.dart';
import 'assistant_connection.dart';

String connectionTypeLabel(ConnectionType type) => switch (type) {
  ConnectionType.sftp => 'SFTP',
  ConnectionType.ftp => 'FTP',
  ConnectionType.ftps => 'FTPS',
  ConnectionType.webdav => 'WebDAV',
  ConnectionType.smb => 'SMB',
  ConnectionType.gdrive => 'Google Drive',
  ConnectionType.onedrive => 'OneDrive',
  ConnectionType.dropbox => 'Dropbox',
  ConnectionType.nextcloud => 'Nextcloud',
  ConnectionType.local => 'Yerel',
};

/// "nas.local:2222", or just the host on the type's usual port.
String connectionAddress(ConnectionProfile profile) {
  final host = profile.host ?? '';
  if (host.isEmpty) return '';
  return profile.port == null || profile.port == profile.defaultPort
      ? host
      : '$host:${profile.port}';
}

/// Opens the connection form filled in with [draft]; the user adds the
/// password and saves. Returns the saved profile, or null.
Future<ConnectionProfile?> openConnectionForm(
  BuildContext context,
  ConnectionProfile draft,
) => showDialog<ConnectionProfile>(
  context: context,
  builder: (_) => ConnectionDialog(draft: draft),
);

/// A server the scan found, as a connection to fill in.
ConnectionProfile draftFromService(DiscoveredService service) {
  final type = switch (service.type) {
    'FTP' => ConnectionType.ftp,
    'SFTP' => ConnectionType.sftp,
    'SMB' => ConnectionType.smb,
    _ => ConnectionType.webdav,
  };
  return ConnectionProfile(
    type: type,
    name: service.host,
    host: service.host,
    port: service.port,
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.icon, required this.title, required this.child});

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant, width: 0.8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
              ],
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    );
  }
}

/// The saved connections: name, type and address, nothing secret.
class AssistantConnectionListCard extends StatelessWidget {
  const AssistantConnectionListCard({super.key, required this.connections});

  final List<ConnectionProfile> connections;

  @override
  Widget build(BuildContext context) {
    final l10n = gen.AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return _Card(
      icon: Icons.lan_outlined,
      title: l10n.assistantConnectionsTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (connections.isEmpty)
            Text(l10n.assistantConnectionsEmpty, style: muted),
          for (final profile in connections)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(profile.name, style: theme.textTheme.bodyMedium),
                  Text(
                    [
                      connectionTypeLabel(profile.type),
                      if (connectionAddress(profile) case final address
                          when address.isNotEmpty)
                        address,
                      ?profile.username,
                    ].join(', '),
                    style: muted,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// What the network scan found, each with a way to fill in the form.
class AssistantScanResultCard extends ConsumerWidget {
  const AssistantScanResultCard({super.key, required this.services});

  final List<DiscoveredService> services;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = gen.AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final saved = ref.watch(connectionRepositoryProvider);
    final web = services.any((service) => service.type == 'WebDAV');
    return _Card(
      icon: Icons.radar_outlined,
      title: l10n.assistantScanTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (services.isEmpty) Text(l10n.assistantScanEmpty, style: muted),
          for (final service in services)
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${service.type}  ${service.host}:${service.port}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                if (sameConnection(draftFromService(service), saved) != null)
                  Text(l10n.assistantScanSaved, style: muted)
                else
                  TextButton(
                    key: ValueKey('scan-${service.host}-${service.port}'),
                    onPressed: () => unawaited(
                      openConnectionForm(context, draftFromService(service)),
                    ),
                    child: Text(l10n.assistantScanPrepare),
                  ),
              ],
            ),
          if (web) ...[
            const SizedBox(height: 4),
            Text(l10n.assistantScanWebHint, style: muted),
          ],
        ],
      ),
    );
  }
}
