import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/storage_provider.dart';
import '../../core/storage/storage_provider_service.dart';
import '../file_operations/file_operations_state.dart';

/// The single resolver for the provider currently owned by a panel.
final panelStorageProviderProvider = Provider.family<StorageProvider, PanelId>((
  ref,
  panelId,
) {
  final providerId = ref.watch(
    panelStateProvider(panelId).select((state) => state.activeTab.providerId),
  );
  if (providerId == 'local') {
    return ref.watch(localStorageProviderProvider);
  }
  final provider = ref.watch(storageProviderRegistryProvider)[providerId];
  if (provider == null) {
    throw StateError(
      'Bağlantı etkin değil veya bağlantı kesilmiş: $providerId',
    );
  }
  return provider;
});
