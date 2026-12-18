import 'package:fir_file_manager/core/icons/item_icons.dart';
import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final theme = ThemeData.light();

  test('catalog ids are unique, so a stored id names one icon', () {
    final ids = ItemIconCatalog.options.map((option) => option.id).toList();
    expect(ids.toSet().length, ids.length);
  });

  test('every default icon is in the catalog the picker shows', () {
    for (final type in ConnectionType.values) {
      final option = ItemIconDefaults.connection(type);
      expect(ItemIconCatalog.byId(option.id), same(option), reason: '$type');
    }
    for (final option in [
      ItemIconDefaults.home,
      ItemIconDefaults.volume,
      ItemIconDefaults.computer,
    ]) {
      expect(ItemIconCatalog.byId(option.id), same(option));
    }
  });

  test('keys tell connections and local places apart', () {
    expect(ItemIconKeys.connection('abc'), 'connection:abc');
    expect(ItemIconKeys.local('/Volumes/Data'), 'local:/Volumes/Data');
    expect(ItemIconKeys.connection('x'), isNot(ItemIconKeys.local('x')));
  });

  test('a stored choice wins over the default, icon and colour', () {
    const key = 'connection:raspi';
    final resolved = resolveItemIcon(
      const {key: ItemIconChoice(iconId: 'router', colorValue: 0xFF2E6B57)},
      key,
      fallback: ItemIconDefaults.connection(ConnectionType.webdav),
      fallbackColor: Colors.blue,
    );
    expect(resolved.icon, ItemIconCatalog.byId('router')!.icon);
    expect(resolved.color, const Color(0xFF2E6B57));
  });

  test('without a choice the default icon and colour are used', () {
    final fallback = ItemIconDefaults.connection(ConnectionType.sftp);
    final resolved = resolveItemIcon(
      const {},
      'connection:none',
      fallback: fallback,
      fallbackColor: Colors.green,
    );
    expect(resolved.icon, fallback.icon);
    expect(resolved.color, Colors.green);
  });

  test('a choice with only an icon keeps the default colour', () {
    final resolved = resolveItemIcon(
      const {'local:/': ItemIconChoice(iconId: 'home')},
      'local:/',
      fallback: ItemIconDefaults.computer,
      fallbackColor: theme.colorScheme.primary,
    );
    expect(resolved.icon, ItemIconDefaults.home.icon);
    expect(resolved.color, theme.colorScheme.primary);
  });

  test('an id no longer in the catalog falls back to the default icon', () {
    final fallback = ItemIconDefaults.connection(ConnectionType.ftp);
    final resolved = resolveItemIcon(
      const {'connection:old': ItemIconChoice(iconId: 'gone-in-v2')},
      'connection:old',
      fallback: fallback,
      fallbackColor: Colors.orange,
    );
    expect(resolved.icon, fallback.icon);
  });

  test('choices survive a JSON round trip', () {
    const choice = ItemIconChoice(iconId: 'dns', colorValue: 0xFFC98A2B);
    expect(ItemIconChoice.fromJson(choice.toJson()), choice);
    const iconOnly = ItemIconChoice(iconId: 'dns');
    expect(ItemIconChoice.fromJson(iconOnly.toJson()), iconOnly);
    expect(ItemIconChoice.fromJson({'color': 1}), isNull);
  });

  test('catalog search matches Turkish and English labels', () {
    final cloud = ItemIconCatalog.search('bulut').map((o) => o.id);
    expect(cloud, contains('cloud'));
    final server = ItemIconCatalog.search('SERVER').map((o) => o.id);
    expect(server, contains('dns'));
    expect(ItemIconCatalog.search(''), ItemIconCatalog.options);
  });
}
