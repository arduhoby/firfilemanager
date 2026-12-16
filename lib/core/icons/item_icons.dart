import 'package:flutter/material.dart';

import '../storage/models/connection_profile.dart';

/// The one source of drive and connection icons.
///
/// The drive bar, the sidebar, the mounted-drive shortcuts and the settings
/// list all resolve an item's icon here, so a user's choice shows the same
/// everywhere. `test/quality/single_icon_source_guard_test.dart` keeps new
/// type-to-icon mappings from appearing anywhere else.
///
/// Choices store a catalog id, never a code point: release builds tree-shake
/// the icon font down to the constant [IconData]s used in code, so an icon
/// rebuilt from a stored number could render as a blank box.

/// Stable keys for items whose icon the user can change.
abstract final class ItemIconKeys {
  /// A saved connection, by its profile id.
  static String connection(String profileId) => 'connection:$profileId';

  /// A local place (home folder, mounted volume, file-system root), by path.
  static String local(String path) => 'local:$path';
}

/// One icon the user can pick.
class ItemIconOption {
  const ItemIconOption(this.id, this.icon, this.label, this.labelTr);

  final String id;
  final IconData icon;

  /// English name, also searched.
  final String label;

  /// Turkish name, also searched.
  final String labelTr;

  String labelFor(Locale locale) =>
      locale.languageCode == 'tr' ? labelTr : label;
}

/// A named colour the user can pick for an item.
class ItemIconSwatch {
  const ItemIconSwatch(this.color, this.label, this.labelTr);

  final Color color;
  final String label;
  final String labelTr;

  String labelFor(Locale locale) =>
      locale.languageCode == 'tr' ? labelTr : label;
}

abstract final class ItemIconCatalog {
  static const options = <ItemIconOption>[
    ItemIconOption('home', Icons.home_rounded, 'Home', 'Ev'),
    ItemIconOption(
      'computer',
      Icons.computer_rounded,
      'Computer',
      'Bilgisayar',
    ),
    ItemIconOption('laptop', Icons.laptop_mac_rounded, 'Laptop', 'Dizüstü'),
    ItemIconOption('storage', Icons.storage_rounded, 'Disk', 'Disk'),
    ItemIconOption('usb', Icons.usb_rounded, 'USB', 'USB'),
    ItemIconOption('sd_card', Icons.sd_storage_rounded, 'SD card', 'SD kart'),
    ItemIconOption('save', Icons.save_rounded, 'Floppy', 'Disket'),
    ItemIconOption('dns', Icons.dns_rounded, 'Server', 'Sunucu'),
    ItemIconOption('terminal', Icons.terminal_rounded, 'Terminal', 'Terminal'),
    ItemIconOption('router', Icons.router_rounded, 'Router', 'Yönlendirici'),
    ItemIconOption('lan', Icons.lan_rounded, 'Network', 'Ağ'),
    ItemIconOption('wifi', Icons.wifi_rounded, 'Wi-Fi', 'Kablosuz'),
    ItemIconOption('public', Icons.public_rounded, 'Internet', 'İnternet'),
    ItemIconOption('cloud', Icons.cloud_rounded, 'Cloud', 'Bulut'),
    ItemIconOption(
      'cloud_queue',
      Icons.cloud_queue_rounded,
      'Cloud outline',
      'Bulut çerçeve',
    ),
    ItemIconOption(
      'cloud_circle',
      Icons.cloud_circle_rounded,
      'Cloud badge',
      'Bulut rozet',
    ),
    ItemIconOption(
      'cloud_sync',
      Icons.cloud_sync_rounded,
      'Cloud sync',
      'Bulut eşitleme',
    ),
    ItemIconOption(
      'cloud_upload',
      Icons.cloud_upload_rounded,
      'Cloud upload',
      'Bulut yükleme',
    ),
    ItemIconOption(
      'add_to_drive',
      Icons.add_to_drive_rounded,
      'Drive',
      'Drive',
    ),
    ItemIconOption('inventory', Icons.inventory_2_rounded, 'Box', 'Kutu'),
    ItemIconOption('folder', Icons.folder_rounded, 'Folder', 'Klasör'),
    ItemIconOption(
      'folder_shared',
      Icons.folder_shared_rounded,
      'Shared folder',
      'Paylaşılan klasör',
    ),
    ItemIconOption(
      'folder_special',
      Icons.folder_special_rounded,
      'Special folder',
      'Özel klasör',
    ),
    ItemIconOption('archive', Icons.archive_rounded, 'Archive', 'Arşiv'),
    ItemIconOption('backup', Icons.backup_rounded, 'Backup', 'Yedek'),
    ItemIconOption('work', Icons.work_rounded, 'Work', 'İş'),
    ItemIconOption('school', Icons.school_rounded, 'School', 'Okul'),
    ItemIconOption(
      'photos',
      Icons.photo_library_rounded,
      'Photos',
      'Fotoğraflar',
    ),
    ItemIconOption('movies', Icons.movie_rounded, 'Videos', 'Videolar'),
    ItemIconOption('music', Icons.library_music_rounded, 'Music', 'Müzik'),
    ItemIconOption('books', Icons.menu_book_rounded, 'Books', 'Kitaplar'),
    ItemIconOption('code', Icons.code_rounded, 'Code', 'Kod'),
    ItemIconOption(
      'board',
      Icons.developer_board_rounded,
      'Single-board computer',
      'Kart bilgisayar',
    ),
    ItemIconOption('memory', Icons.memory_rounded, 'Device', 'Cihaz'),
    ItemIconOption('lock', Icons.lock_rounded, 'Secure', 'Güvenli'),
    ItemIconOption('key', Icons.key_rounded, 'Key', 'Anahtar'),
    ItemIconOption('star', Icons.star_rounded, 'Star', 'Yıldız'),
    ItemIconOption('favorite', Icons.favorite_rounded, 'Heart', 'Kalp'),
    ItemIconOption('rocket', Icons.rocket_launch_rounded, 'Rocket', 'Roket'),
  ];

  static const swatches = <ItemIconSwatch>[
    ItemIconSwatch(Color(0xFF2E6B57), 'Fir', 'Köknar'),
    ItemIconSwatch(Color(0xFF5E8C3A), 'Pine', 'Çam'),
    ItemIconSwatch(Color(0xFF2F6FB0), 'Sky', 'Gök'),
    ItemIconSwatch(Color(0xFF3F51B5), 'Indigo', 'Çivit'),
    ItemIconSwatch(Color(0xFF7A4E9C), 'Plum', 'Erik'),
    ItemIconSwatch(Color(0xFFC2564A), 'Coral', 'Mercan'),
    ItemIconSwatch(Color(0xFFC98A2B), 'Resin', 'Reçine'),
    ItemIconSwatch(Color(0xFF5B6770), 'Slate', 'Arduvaz'),
  ];

  static final Map<String, ItemIconOption> _byId = {
    for (final option in options) option.id: option,
  };

  static ItemIconOption? byId(String id) => _byId[id];

  /// Options whose id or either name contains [query], case ignored.
  static List<ItemIconOption> search(String query) {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return options;
    return [
      for (final option in options)
        if (option.id.contains(needle) ||
            option.label.toLowerCase().contains(needle) ||
            option.labelTr.toLowerCase().contains(needle))
          option,
    ];
  }
}

/// Default icons and colours, used until the user picks something else.
abstract final class ItemIconDefaults {
  static ItemIconOption get home => ItemIconCatalog.byId('home')!;
  static ItemIconOption get volume => ItemIconCatalog.byId('storage')!;
  static ItemIconOption get computer => ItemIconCatalog.byId('computer')!;

  static ItemIconOption connection(ConnectionType type) =>
      ItemIconCatalog.byId(switch (type) {
        ConnectionType.sftp => 'terminal',
        ConnectionType.ftp || ConnectionType.ftps => 'folder_shared',
        ConnectionType.webdav => 'cloud',
        ConnectionType.smb => 'lan',
        ConnectionType.gdrive => 'add_to_drive',
        ConnectionType.dropbox => 'inventory',
        ConnectionType.onedrive => 'cloud_circle',
        ConnectionType.nextcloud => 'cloud_sync',
        ConnectionType.local => 'computer',
      })!;

  static Color connectionColor(ConnectionType type, ColorScheme scheme) =>
      switch (type) {
        ConnectionType.sftp => Colors.green,
        ConnectionType.ftp => Colors.orange,
        ConnectionType.ftps => Colors.deepOrange,
        ConnectionType.webdav => Colors.blue,
        ConnectionType.smb => Colors.purple,
        ConnectionType.gdrive => Colors.red,
        ConnectionType.dropbox => Colors.indigo,
        ConnectionType.onedrive => Colors.blueAccent,
        ConnectionType.nextcloud => Colors.lightBlue,
        ConnectionType.local => scheme.primary,
      };
}

/// The user's choice for one item: a catalog icon and an optional colour.
@immutable
class ItemIconChoice {
  const ItemIconChoice({required this.iconId, this.colorValue});

  final String iconId;

  /// ARGB colour; null keeps the item's default colour.
  final int? colorValue;

  Map<String, Object> toJson() => {
    'icon': iconId,
    if (colorValue != null) 'color': colorValue!,
  };

  /// Null for anything that is not a stored choice.
  static ItemIconChoice? fromJson(Object? json) {
    if (json is! Map) return null;
    final icon = json['icon'];
    if (icon is! String || icon.isEmpty) return null;
    final color = json['color'];
    return ItemIconChoice(
      iconId: icon,
      colorValue: color is int ? color : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ItemIconChoice &&
      other.iconId == iconId &&
      other.colorValue == colorValue;

  @override
  int get hashCode => Object.hash(iconId, colorValue);

  @override
  String toString() => 'ItemIconChoice($iconId, $colorValue)';
}

@immutable
class ResolvedItemIcon {
  const ResolvedItemIcon(this.icon, this.color);

  final IconData icon;
  final Color color;
}

/// The icon and colour to draw for the item at [key]: the user's choice from
/// [custom] when there is one whose icon is still in the catalog, otherwise
/// [fallback] and [fallbackColor].
ResolvedItemIcon resolveItemIcon(
  Map<String, ItemIconChoice> custom,
  String key, {
  required ItemIconOption fallback,
  required Color fallbackColor,
}) {
  final choice = custom[key];
  final option = choice == null ? null : ItemIconCatalog.byId(choice.iconId);
  return ResolvedItemIcon(
    option?.icon ?? fallback.icon,
    choice?.colorValue == null ? fallbackColor : Color(choice!.colorValue!),
  );
}
