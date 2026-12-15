import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/models/connection_profile.dart';
import '../../core/storage/storage_provider.dart';
import '../../core/storage/storage_provider_service.dart';
import '../../l10n/generated/app_localizations.dart' as gen;
import 'connection_repository.dart';

/// Dialog for adding or editing a remote or cloud connection profile.
class ConnectionDialog extends ConsumerStatefulWidget {
  const ConnectionDialog({this.existingProfile, super.key});

  final ConnectionProfile? existingProfile;

  @override
  ConsumerState<ConnectionDialog> createState() => _ConnectionDialogState();
}

class _ConnectionDialogState extends ConsumerState<ConnectionDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _hostController;
  late final TextEditingController _portController;
  late final TextEditingController _usernameController;
  late final TextEditingController _passwordController;
  ConnectionType _selectedType = ConnectionType.sftp;
  AuthMethod _selectedAuth = AuthMethod.password;
  bool _obscurePassword = true;
  bool _isSaving = false;

  bool get _isCloud => switch (_selectedType) {
    ConnectionType.gdrive ||
    ConnectionType.onedrive ||
    ConnectionType.dropbox => true,
    _ => false,
  };

  String _typeLabel(ConnectionType type) => switch (type) {
    ConnectionType.sftp => 'SFTP',
    ConnectionType.ftp => 'FTP',
    ConnectionType.ftps => 'FTPS',
    ConnectionType.webdav => 'WebDAV',
    ConnectionType.smb => 'Network / SMB',
    ConnectionType.gdrive => 'Google Drive',
    ConnectionType.onedrive => 'OneDrive',
    ConnectionType.dropbox => 'Dropbox',
    ConnectionType.nextcloud => 'Nextcloud',
    ConnectionType.local => 'Yerel',
  };

  IconData _typeIcon(ConnectionType type) => switch (type) {
    ConnectionType.sftp => Icons.terminal_rounded,
    ConnectionType.ftp || ConnectionType.ftps => Icons.folder_shared_rounded,
    ConnectionType.webdav || ConnectionType.nextcloud => Icons.cloud_outlined,
    ConnectionType.smb => Icons.dns_rounded,
    ConnectionType.gdrive => Icons.add_to_drive_rounded,
    ConnectionType.onedrive => Icons.cloud_circle_rounded,
    ConnectionType.dropbox => Icons.inventory_2_outlined,
    ConnectionType.local => Icons.computer_outlined,
  };

  @override
  void initState() {
    super.initState();
    final profile = widget.existingProfile;
    _selectedType = profile?.type ?? ConnectionType.sftp;
    _selectedAuth = profile?.authMethod ?? AuthMethod.password;
    _nameController = TextEditingController(text: profile?.name ?? '');
    _hostController = TextEditingController(text: profile?.host ?? '');
    _portController = TextEditingController(
      text:
          (profile?.port ??
                  ConnectionProfile(type: _selectedType, name: '').defaultPort)
              .toString(),
    );
    _usernameController = TextEditingController(text: profile?.username ?? '');
    _passwordController = TextEditingController();
    if (profile != null && !_isCloud) {
      unawaited(_loadPassword(profile.id));
    }
  }

  Future<void> _loadPassword(String id) async {
    final password = await ref
        .read(connectionRepositoryProvider.notifier)
        .getPassword(id);
    if (mounted) _passwordController.text = password ?? '';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _hostController.dispose();
    _portController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _selectType(ConnectionType type) {
    if (type == _selectedType) return;
    setState(() {
      _selectedType = type;
      _selectedAuth = _isCloud ? AuthMethod.oauth2 : AuthMethod.password;
      if (_isCloud) {
        _hostController.clear();
        _portController.clear();
      } else {
        _portController.text = ConnectionProfile(
          type: type,
          name: '',
        ).defaultPort.toString();
      }
    });
  }

  void _onHostChanged(String value) {
    var raw = value.trim();
    bool updated = false;
    for (final scheme in ['ftp://', 'ftps://', 'sftp://', 'http://', 'https://']) {
      if (raw.toLowerCase().startsWith(scheme)) {
        raw = raw.substring(scheme.length);
        updated = true;
      }
    }
    if (raw.contains('/')) {
      raw = raw.split('/').first;
      updated = true;
    }
    if (raw.contains(':')) {
      final parts = raw.split(':');
      if (parts.length > 1) {
        final parsedPort = int.tryParse(parts[1]);
        if (parsedPort != null) {
          _portController.text = parsedPort.toString();
          raw = parts[0];
          updated = true;
        }
      }
    }
    if (updated) {
      _hostController.text = raw;
      _hostController.selection = TextSelection.fromPosition(
        TextPosition(offset: raw.length),
      );
    }
    setState(() {});
  }

  ConnectionProfile _buildProfile() {
    var rawHost = _hostController.text.trim();
    if (rawHost.startsWith('ftp://')) rawHost = rawHost.substring(6);
    if (rawHost.startsWith('ftps://')) rawHost = rawHost.substring(7);
    if (rawHost.startsWith('sftp://')) rawHost = rawHost.substring(7);
    if (rawHost.startsWith('http://')) rawHost = rawHost.substring(7);
    if (rawHost.startsWith('https://')) rawHost = rawHost.substring(8);
    String? extractedPath;
    if (rawHost.contains('/')) {
      final slashIndex = rawHost.indexOf('/');
      extractedPath = rawHost.substring(slashIndex);
      rawHost = rawHost.substring(0, slashIndex);
    }
    int? parsedPort;
    if (rawHost.contains(':')) {
      final parts = rawHost.split(':');
      rawHost = parts.first;
      if (parts.length > 1) {
        parsedPort = int.tryParse(parts[1]);
      }
    }
    final host = rawHost.trim();
    final effectivePort =
        parsedPort ?? int.tryParse(_portController.text.trim());
    final existing = widget.existingProfile;
    final defaultPath = existing?.defaultPath ??
        (extractedPath?.isNotEmpty == true ? extractedPath! : '/');
    return ConnectionProfile(
      id: existing?.id,
      name: _isCloud
          ? (existing?.name ?? _typeLabel(_selectedType))
          : (_nameController.text.trim().isEmpty
                ? host
                : _nameController.text.trim()),
      type: _selectedType,
      host: _isCloud || host.isEmpty ? null : host,
      port: _isCloud ? null : effectivePort,
      username:
          _selectedAuth == AuthMethod.anonymous ||
              _isCloud ||
              _usernameController.text.trim().isEmpty
          ? null
          : _usernameController.text.trim(),
      authMethod: _isCloud ? AuthMethod.oauth2 : _selectedAuth,
      defaultPath: defaultPath,
      autoConnect: existing?.autoConnect ?? false,
      color: existing?.color,
      icon: existing?.icon,
    );
  }

  bool get _isValid => _isCloud || _hostController.text.trim().isNotEmpty;

  ConnectionProfile? _existingDuplicate(ConnectionProfile profile) {
    if (widget.existingProfile != null) return null;
    for (final saved in ref.read(connectionRepositoryProvider)) {
      if (_isCloud && saved.type == profile.type) return saved;
      if (saved.type == profile.type &&
          saved.host?.toLowerCase() == profile.host?.toLowerCase() &&
          saved.username?.toLowerCase() == profile.username?.toLowerCase()) {
        return saved;
      }
    }
    return null;
  }

  Future<void> _saveNetwork() async {
    if (!_isValid || _isSaving) return;
    await _persist();
  }

  Future<void> _saveAndConnectCloud() async {
    if (_isSaving) return;
    await _persist(connectCloud: true);
  }

  Future<void> _persist({bool connectCloud = false}) async {
    setState(() => _isSaving = true);
    try {
      final profile = _buildProfile();
      final duplicate = _existingDuplicate(profile);
      if (duplicate != null && !_isCloud) {
        throw StateError(
          '${profile.name} bağlantısı zaten ekli! Tekrar eklenemez.',
        );
      }
      final repo = ref.read(connectionRepositoryProvider.notifier);
      // A cloud profile identifies the authenticated account for that
      // provider. Adding it again should use the saved profile (and its
      // credentials/API-key fallback) rather than create a duplicate or run
      // an unnecessary second authorization flow.
      if (duplicate != null) {
        await _connectCloudProfile(duplicate, repo);
        if (mounted) Navigator.pop(context, duplicate);
        return;
      }
      final exists =
          widget.existingProfile != null && repo.getById(profile.id) != null;
      final password =
          _selectedAuth == AuthMethod.anonymous ||
              _isCloud ||
              _passwordController.text.isEmpty
          ? null
          : _passwordController.text;
      if (connectCloud) {
        await _connectCloudProfile(profile, repo);
      }
      // Do not leave an unusable saved cloud profile behind when browser
      // authorization is cancelled or provider configuration is incomplete.
      if (exists) {
        await repo.updateConnection(profile, password: password);
      } else {
        await repo.addConnection(profile, password: password);
      }
      if (mounted) Navigator.pop(context, profile);
    } catch (error) {
      if (mounted) {
        setState(() => _isSaving = false);
        if (connectCloud) {
          await _showCloudConnectionError(error);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Hata: $error'),
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
          );
        }
      }
    }
  }

  Future<void> _connectCloudProfile(
    ConnectionProfile profile,
    ConnectionRepository repository,
  ) async {
    // The registry loads the configured API-key fallback when profile keys
    // are absent. Reading by the saved profile ID is important when reusing
    // an existing cloud connection.
    final provider = await ref
        .read(storageProviderRegistryProvider.notifier)
        .getOrCreate(
          profile,
          clientId: await repository.getClientId(profile.id),
          clientSecret: await repository.getClientSecret(profile.id),
        );
    if (!provider.isConnected) {
      throw StateError('Bulut hesabına bağlanılamadı.');
    }
  }

  Future<void> _showCloudConnectionError(Object error) => showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      title: const Text('Bulut bağlantısı kurulamadı'),
      content: SizedBox(
        width: 420,
        child: SelectableText(
          error is StorageException ? error.message : 'Hata: $error',
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Tamam'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = gen.AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final anonymous = _selectedAuth == AuthMethod.anonymous;
    const types = [
      ConnectionType.sftp,
      ConnectionType.ftp,
      ConnectionType.ftps,
      ConnectionType.webdav,
      ConnectionType.smb,
      ConnectionType.gdrive,
      ConnectionType.onedrive,
      ConnectionType.dropbox,
      ConnectionType.nextcloud,
    ];
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(
        widget.existingProfile == null
            ? l10n.connectionAddNew
            : l10n.connectionEdit,
      ),
      content: SizedBox(
        width: 450,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text('Bağlantı türü', style: theme.textTheme.titleSmall),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: types
                    .map(
                      (type) => _ConnectionTypeChoice(
                        icon: _typeIcon(type),
                        label: _typeLabel(type),
                        selected: type == _selectedType,
                        onTap: () => _selectType(type),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 20),
              if (_isCloud)
                _cloudContent(theme)
              else
                _networkContent(l10n, anonymous),
            ],
          ),
        ),
      ),
      actions: [
        if (!_isCloud)
          OutlinedButton(
            onPressed: _isSaving ? null : () => Navigator.pop(context),
            child: Text(l10n.actionCancel),
          ),
        FilledButton(
          onPressed: _isSaving || (!_isCloud && !_isValid)
              ? null
              : (_isCloud ? _saveAndConnectCloud : _saveNetwork),
          child: _isSaving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(_isCloud ? 'Bağlan' : 'Kaydet'),
        ),
      ],
    );
  }

  Widget _cloudContent(ThemeData theme) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: theme.colorScheme.primaryContainer.withValues(alpha: .45),
      borderRadius: BorderRadius.circular(10),
    ),
    child: const Text(
      'Şimdi sizi web sayfasına yönlendireceğim. Gerekli onayları verdikten sonra sayfayı kapatabilirsiniz. Ardından uygulamaya dönüp kullanabilirsiniz.',
    ),
  );

  Widget _networkContent(gen.AppLocalizations l10n, bool anonymous) => Column(
    children: [
      TextField(
        controller: _nameController,
        decoration: const InputDecoration(
          labelText: 'Bağlantı ismi (isteğe bağlı)',
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            flex: 3,
            child: TextField(
              controller: _hostController,
              onChanged: _onHostChanged,
              decoration: InputDecoration(
                labelText: 'Sunucu',
                border: const OutlineInputBorder(),
                errorText: _hostController.text.trim().isEmpty
                    ? 'Zorunlu alan'
                    : null,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _portController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: l10n.connectionPort,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text('Bağlantı şekli:'),
          const SizedBox(width: 8),
          const Text('Anonim'),
          Switch(
            value: !anonymous,
            onChanged: (password) => setState(
              () => _selectedAuth = password
                  ? AuthMethod.password
                  : AuthMethod.anonymous,
            ),
          ),
          const Text('Şifreli'),
        ],
      ),
      const SizedBox(height: 12),
      TextField(
        enabled: !anonymous,
        controller: _usernameController,
        decoration: InputDecoration(
          labelText: l10n.connectionUsername,
          border: const OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 16),
      TextField(
        enabled: !anonymous,
        controller: _passwordController,
        obscureText: _obscurePassword,
        decoration: InputDecoration(
          labelText: l10n.connectionPassword,
          border: const OutlineInputBorder(),
          suffixIcon: IconButton(
            icon: Icon(
              _obscurePassword ? Icons.visibility : Icons.visibility_off,
            ),
            onPressed: anonymous
                ? null
                : () => setState(() => _obscurePassword = !_obscurePassword),
          ),
        ),
      ),
    ],
  );
}

class _ConnectionTypeChoice extends StatelessWidget {
  const _ConnectionTypeChoice({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ChoiceChip(
    avatar: Icon(icon, size: 18),
    label: Text(label),
    selected: selected,
    onSelected: (_) => onTap(),
  );
}
