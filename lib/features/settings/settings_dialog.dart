import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/platform/llama_server_locator.dart';
import '../../core/settings/settings_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/generated/app_localizations.dart';
import 'api_keys_dialog.dart';
import 'assistant_settings_section.dart';
import 'connection_transfer_policy_section.dart';
import 'font_settings_section.dart';

final packageInfoProvider = FutureProvider<PackageInfo>(
  (ref) => PackageInfo.fromPlatform(),
);

class SettingsDialog extends ConsumerStatefulWidget {
  const SettingsDialog({super.key});

  @override
  ConsumerState<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends ConsumerState<SettingsDialog> {
  late final ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final packageInfo = ref.watch(packageInfoProvider);

    return Dialog(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 500,
          maxHeight: MediaQuery.sizeOf(context).height * 0.82,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 10, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.tune_rounded, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'Ayarlar',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: l10n.actionCancel,
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(
                    context,
                  ).copyWith(scrollbars: false),
                  child: Scrollbar(
                    controller: _scrollController,
                    thumbVisibility: true,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerLow
                              .withValues(alpha: 0.52),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: theme.dividerColor.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Material(
                          type: MaterialType.transparency,
                          borderRadius: BorderRadius.circular(12),
                          child: SingleChildScrollView(
                            controller: _scrollController,
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const _CompactSectionTitle(
                                  icon: Icons.palette_outlined,
                                  label: 'Görünüm',
                                ),
                                ListTile(
                                  dense: true,
                                  visualDensity: VisualDensity.compact,
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('Tema'),
                                  trailing: DropdownButton<AppThemeMode>(
                                    value: settings.themeMode,
                                    onChanged: (mode) {
                                      if (mode != null) {
                                        ref
                                            .read(settingsProvider.notifier)
                                            .setThemeMode(mode);
                                      }
                                    },
                                    items: AppThemeMode.values.map((mode) {
                                      return DropdownMenuItem(
                                        value: mode,
                                        child: Text(mode.name),
                                      );
                                    }).toList(),
                                  ),
                                ),
                                const Divider(),

                                ListTile(
                                  dense: true,
                                  visualDensity: VisualDensity.compact,
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('Dil'),
                                  trailing: DropdownButton<Locale?>(
                                    value: settings.locale,
                                    onChanged: (locale) {
                                      ref
                                          .read(settingsProvider.notifier)
                                          .setLocale(locale);
                                    },
                                    items: const [
                                      DropdownMenuItem(
                                        value: null,
                                        child: Text('Sistem'),
                                      ),
                                      DropdownMenuItem(
                                        value: Locale('en'),
                                        child: Text('English'),
                                      ),
                                      DropdownMenuItem(
                                        value: Locale('tr'),
                                        child: Text('Türkçe'),
                                      ),
                                    ],
                                  ),
                                ),
                                const Divider(),

                                // ── Tek Panel Modu ───────────────────────────────────────────
                                SwitchListTile(
                                  dense: true,
                                  visualDensity: VisualDensity.compact,
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('Tek Panel Modu'),
                                  subtitle: const Text(
                                    'İkili panel yerine tek panel kullan.',
                                  ),
                                  value: settings.singlePanelMode,
                                  onChanged: (val) {
                                    ref
                                        .read(settingsProvider.notifier)
                                        .setSinglePanelMode(val);
                                  },
                                ),
                                const Divider(),

                                _CompactSectionTitle(
                                  icon: Icons.text_fields_rounded,
                                  label: l10n.fontsSectionTitle,
                                ),
                                const FontSettingsSection(),
                                const Divider(),

                                if (localAssistantSupported) ...[
                                  _CompactSectionTitle(
                                    icon: Icons.auto_awesome_outlined,
                                    label: l10n.assistantSettingsTitle,
                                  ),
                                  const AssistantSettingsSection(),
                                  const Divider(),
                                ],

                                const _CompactSectionTitle(
                                  icon: Icons.tune_outlined,
                                  label: 'Klasik panel tercihleri',
                                ),
                                SwitchListTile(
                                  key: const ValueKey('show-hidden-default'),
                                  dense: true,
                                  visualDensity: VisualDensity.compact,
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('Gizli dosyaları göster'),
                                  subtitle: const Text(
                                    'Yeni paneller gizli dosyaları önceden görünür olarak başlatır.',
                                  ),
                                  value: settings.showHiddenByDefault,
                                  onChanged: (val) => unawaited(
                                    ref
                                        .read(settingsProvider.notifier)
                                        .setShowHiddenByDefault(val),
                                  ),
                                ),
                                const Divider(height: 8),
                                ListTile(
                                  dense: true,
                                  visualDensity: VisualDensity.compact,
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(
                                    Icons.arrow_upward_outlined,
                                  ),
                                  title: const Text('Varsayılan sıralama'),
                                  subtitle: const Text(
                                    'Yeni panellerde sınıflama: alan ve yön.',
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      _SortOrderSegmented(
                                        value: settings.defaultSortAscending,
                                        onChanged: (ascending) => unawaited(
                                          ref
                                              .read(settingsProvider.notifier)
                                              .setDefaultSortAscending(
                                                ascending,
                                              ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      DropdownButton<String>(
                                        value:
                                            settings.defaultSortFieldName,
                                        underline: const SizedBox.shrink(),
                                        items: const [
                                          DropdownMenuItem(
                                            value: 'name',
                                            child: Text('Ad'),
                                          ),
                                          DropdownMenuItem(
                                            value: 'date',
                                            child: Text('Tarih'),
                                          ),
                                          DropdownMenuItem(
                                            value: 'size',
                                            child: Text('Boyut'),
                                          ),
                                          DropdownMenuItem(
                                            value: 'type',
                                            child: Text('Tür'),
                                          ),
                                        ],
                                        onChanged: (name) {
                                          if (name != null) {
                                            unawaited(
                                              ref
                                                  .read(
                                                    settingsProvider.notifier,
                                                  )
                                                  .setDefaultSortFieldName(
                                                    name,
                                                  ),
                                            );
                                          }
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                                const Divider(),

                                const _CompactSectionTitle(
                                  icon: Icons.dashboard_customize_outlined,
                                  label: 'Paneller ve sürücüler',
                                ),
                                _PanelAppearanceSettings(settings: settings),
                                const Divider(),

                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: theme.dividerColor.withValues(
                                        alpha: 0.55,
                                      ),
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      10,
                                      4,
                                      10,
                                      8,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const _CompactSectionTitle(
                                          icon: Icons.sync_alt_outlined,
                                          label: 'Dosya işlemleri',
                                        ),
                                        SwitchListTile(
                                          dense: true,
                                          visualDensity: VisualDensity.compact,
                                          contentPadding: EdgeInsets.zero,
                                          title: const Text(
                                            'İşlem tamamlanma sesi',
                                          ),
                                          subtitle: const Text(
                                            'Kopyalama, taşıma veya senkron tamamen bittiğinde bir kez çalar.',
                                          ),
                                          value: settings.playAnimationSounds,
                                          onChanged: (val) {
                                            ref
                                                .read(settingsProvider.notifier)
                                                .setPlayAnimationSounds(val);
                                          },
                                        ),
                                        const Divider(height: 8),
                                        SwitchListTile(
                                          key: const ValueKey('verify-copies'),
                                          dense: true,
                                          visualDensity: VisualDensity.compact,
                                          contentPadding: EdgeInsets.zero,
                                          title: const Text(
                                            'Kopyalama sonrası doğrula',
                                          ),
                                          subtitle: const Text(
                                            'Hedefi yeniden tarar; ağ kopyalamalarını yavaşlatabilir. '
                                            'Taşımada, kaynak silinmeden önce hedefin varlığı yine kontrol edilir.',
                                          ),
                                          value: settings.verifyCopies,
                                          onChanged: (value) => unawaited(
                                            ref
                                                .read(settingsProvider.notifier)
                                                .setVerifyCopies(value),
                                          ),
                                        ),
                                        const Divider(height: 8),
                                        const ConnectionTransferPolicySection(),
                                      ],
                                    ),
                                  ),
                                ),
                                const Divider(),

                                const _CompactSectionTitle(
                                  icon: Icons.cloud_outlined,
                                  label: 'Bulut servisleri',
                                ),
                                ListTile(
                                  dense: true,
                                  visualDensity: VisualDensity.compact,
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(Icons.vpn_key_outlined),
                                  title: const Text('API anahtarları'),
                                  subtitle: const Text(
                                    'Google Drive ve Dropbox OAuth bilgileri',
                                  ),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () => unawaited(
                                    showDialog<void>(
                                      context: context,
                                      builder: (_) => const ApiKeysDialog(),
                                    ),
                                  ),
                                ),
                                const Divider(),

                                const _CompactSectionTitle(
                                  icon: Icons.wallpaper_outlined,
                                  label: 'Arkaplan',
                                ),

                                // Önizleme
                                if (settings.backgroundImagePath != null)
                                  _WallpaperPreview(
                                    path: settings.backgroundImagePath!,
                                    opacity: settings.backgroundOpacity,
                                  )
                                else
                                  _EmptyWallpaperPlaceholder(),

                                const SizedBox(height: 10),

                                // Seç / Kaldır butonları
                                Row(
                                  children: [
                                    FilledButton.tonalIcon(
                                      onPressed: () async {
                                        final result = await FilePicker.platform
                                            .pickFiles(
                                              type: FileType.image,
                                              allowMultiple: false,
                                            );
                                        if (result != null &&
                                            result.files.single.path != null) {
                                          await ref
                                              .read(settingsProvider.notifier)
                                              .setBackgroundImagePath(
                                                result.files.single.path!,
                                              );
                                        }
                                      },
                                      icon: const Icon(
                                        Icons.photo_library_outlined,
                                        size: 16,
                                      ),
                                      label: const Text('Resim Seç'),
                                    ),
                                    if (settings.backgroundImagePath !=
                                        null) ...[
                                      const SizedBox(width: 8),
                                      OutlinedButton.icon(
                                        onPressed: () {
                                          ref
                                              .read(settingsProvider.notifier)
                                              .setBackgroundImagePath(null);
                                        },
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 16,
                                        ),
                                        label: const Text('Kaldır'),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor:
                                              theme.colorScheme.error,
                                          side: BorderSide(
                                            color: theme.colorScheme.error
                                                .withValues(alpha: 0.5),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),

                                // Opaklık slider
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    SizedBox(
                                      width: 80,
                                      child: Text(
                                        'Şeffaflık',
                                        style: theme.textTheme.bodyMedium,
                                      ),
                                    ),
                                    Expanded(
                                      child: Slider(
                                        value: settings.backgroundOpacity,
                                        min: 0.0,
                                        max: 0.95,
                                        divisions: 19,
                                        label:
                                            '${(settings.backgroundOpacity * 100).round()}%',
                                        onChanged: (val) {
                                          ref
                                              .read(settingsProvider.notifier)
                                              .setBackgroundOpacity(val);
                                        },
                                      ),
                                    ),
                                    SizedBox(
                                      width: 38,
                                      child: Text(
                                        '${(settings.backgroundOpacity * 100).round()}%',
                                        style: theme.textTheme.bodySmall,
                                        textAlign: TextAlign.right,
                                      ),
                                    ),
                                  ],
                                ),
                                const Divider(),
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(Icons.info_outline),
                                  title: const Text('Sürüm'),
                                  trailing: packageInfo.when(
                                    data: (info) => Text(
                                      info.buildNumber.isEmpty
                                          ? info.version
                                          : '${info.version} (${info.buildNumber})',
                                    ),
                                    loading: () => const SizedBox.square(
                                      dimension: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                    error: (error, stackTrace) =>
                                        const Text('Bilgi alınamadı'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactSectionTitle extends StatelessWidget {
  const _CompactSectionTitle({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 6),
      child: Row(
        children: [
          Icon(icon, size: 16, color: theme.colorScheme.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _PanelAppearanceSettings extends ConsumerWidget {
  const _PanelAppearanceSettings({required this.settings});

  final SettingsState settings;

  static const _colors = <Color>[
    Color(0xFF6750A4),
    Color(0xFF1976D2),
    Color(0xFF00897B),
    Color(0xFFEF6C00),
    Color(0xFFC62828),
    Color(0xFF546E7A),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final selectedColor = Color(settings.activePanelColorValue);
    final settingsNotifier = ref.read(settingsProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Aktif panel rengi', style: theme.textTheme.bodyMedium),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: _colors
              .map(
                (color) => Tooltip(
                  message: 'Aktif panel rengi',
                  child: InkWell(
                    key: ValueKey('active-panel-color-${color.toARGB32()}'),
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => settingsNotifier.setActivePanelColor(color),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selectedColor.toARGB32() == color.toARGB32()
                              ? theme.colorScheme.onSurface
                              : Colors.transparent,
                          width: 2,
                        ),
                        boxShadow: selectedColor.toARGB32() == color.toARGB32()
                            ? [
                                BoxShadow(
                                  color: color.withValues(alpha: 0.45),
                                  blurRadius: 6,
                                  spreadRadius: 1,
                                ),
                              ]
                            : null,
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            const Icon(Icons.opacity_outlined, size: 16),
            const SizedBox(width: 6),
            const Text('Vurgu şeffaflığı'),
            Expanded(
              child: Slider(
                value: settings.activePanelOpacity,
                min: 0.05,
                max: 0.5,
                divisions: 9,
                label: '${(settings.activePanelOpacity * 100).round()}%',
                onChanged: settingsNotifier.setActivePanelOpacity,
              ),
            ),
            SizedBox(
              width: 34,
              child: Text(
                '${(settings.activePanelOpacity * 100).round()}%',
                textAlign: TextAlign.right,
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        DropdownButtonFormField<DriveDisplayMode>(
          key: const ValueKey('drive-display-mode'),
          value: settings.driveDisplayMode,
          isDense: true,
          decoration: const InputDecoration(
            labelText: 'Sürücü çubuğu',
            prefixIcon: Icon(Icons.storage_outlined, size: 18),
            isDense: true,
          ),
          items: const [
            DropdownMenuItem(
              value: DriveDisplayMode.iconOnly,
              child: Text('Yalnız ikon'),
            ),
            DropdownMenuItem(
              value: DriveDisplayMode.iconAndLabel,
              child: Text('İkon ve sürücü adı'),
            ),
            DropdownMenuItem(
              value: DriveDisplayMode.labelOnly,
              child: Text('Yalnız sürücü adı'),
            ),
          ],
          onChanged: (value) {
            if (value != null) settingsNotifier.setDriveDisplayMode(value);
          },
        ),
        const SizedBox(height: 4),
        Text(
          'En az ikon veya sürücü adı her zaman görünür. Yalnız ikon modunda üzerine gelince harf ve ad gösterilir.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

// ── Wallpaper preview widget ─────────────────────────────────────────────────

class _WallpaperPreview extends StatelessWidget {
  const _WallpaperPreview({required this.path, required this.opacity});

  final String path;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Stack(
        children: [
          SizedBox(
            width: double.infinity,
            height: 120,
            child: Image.file(
              File(path),
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                color: theme.colorScheme.surfaceContainerHighest,
                child: const Center(
                  child: Icon(Icons.broken_image_outlined, size: 40),
                ),
              ),
            ),
          ),
          // Show the same overlay that will appear behind the app
          Container(
            width: double.infinity,
            height: 120,
            color: (isDark ? Colors.black : Colors.white).withValues(
              alpha: opacity,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyWallpaperPlaceholder extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      height: 80,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.colorScheme.outlineVariant, width: 1),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.image_outlined,
              size: 28,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 4),
            Text(
              'Resim seçilmedi',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SortOrderSegmented extends StatelessWidget {
  const _SortOrderSegmented({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SegmentedButton<bool>(
      segments: const [
        ButtonSegment(value: true, icon: Icon(Icons.arrow_upward, size: 16)),
        ButtonSegment(value: false, icon: Icon(Icons.arrow_downward, size: 16)),
      ],
      selected: {value},
      showSelectedIcon: false,
      emptySelectionAllowed: false,
      style: ButtonStyle(
        visualDensity: VisualDensity.compact,
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        ),
        side: WidgetStatePropertyAll(
          BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      onSelectionChanged: (selection) => onChanged(selection.first),
    );
  }
}
