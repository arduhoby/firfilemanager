// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'storage_provider_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Manages [StorageProvider] instances — one per connection profile.
///
/// This is the central registry for all active storage providers. The UI
/// requests a provider by profile ID (or 'local' for the local filesystem),
/// and this service returns the connected instance.

@ProviderFor(StorageProviderRegistry)
final storageProviderRegistryProvider = StorageProviderRegistryProvider._();

/// Manages [StorageProvider] instances — one per connection profile.
///
/// This is the central registry for all active storage providers. The UI
/// requests a provider by profile ID (or 'local' for the local filesystem),
/// and this service returns the connected instance.
final class StorageProviderRegistryProvider
    extends
        $NotifierProvider<
          StorageProviderRegistry,
          Map<String, StorageProvider>
        > {
  /// Manages [StorageProvider] instances — one per connection profile.
  ///
  /// This is the central registry for all active storage providers. The UI
  /// requests a provider by profile ID (or 'local' for the local filesystem),
  /// and this service returns the connected instance.
  StorageProviderRegistryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'storageProviderRegistryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$storageProviderRegistryHash();

  @$internal
  @override
  StorageProviderRegistry create() => StorageProviderRegistry();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Map<String, StorageProvider> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Map<String, StorageProvider>>(value),
    );
  }
}

String _$storageProviderRegistryHash() =>
    r'90ab211c874a062e04361e06688d893880e02fd3';

/// Manages [StorageProvider] instances — one per connection profile.
///
/// This is the central registry for all active storage providers. The UI
/// requests a provider by profile ID (or 'local' for the local filesystem),
/// and this service returns the connected instance.

abstract class _$StorageProviderRegistry
    extends $Notifier<Map<String, StorageProvider>> {
  Map<String, StorageProvider> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref
            as $Ref<Map<String, StorageProvider>, Map<String, StorageProvider>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<
                Map<String, StorageProvider>,
                Map<String, StorageProvider>
              >,
              Map<String, StorageProvider>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Convenience provider to get the local storage provider

@ProviderFor(localStorageProvider)
final localStorageProviderProvider = LocalStorageProviderProvider._();

/// Convenience provider to get the local storage provider

final class LocalStorageProviderProvider
    extends
        $FunctionalProvider<StorageProvider, StorageProvider, StorageProvider>
    with $Provider<StorageProvider> {
  /// Convenience provider to get the local storage provider
  LocalStorageProviderProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'localStorageProviderProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$localStorageProviderHash();

  @$internal
  @override
  $ProviderElement<StorageProvider> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  StorageProvider create(Ref ref) {
    return localStorageProvider(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(StorageProvider value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<StorageProvider>(value),
    );
  }
}

String _$localStorageProviderHash() =>
    r'77c4b3bd9b99ecde10233ae5c8ceb8088ef5d9dd';
