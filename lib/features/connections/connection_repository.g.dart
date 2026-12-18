// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'connection_repository.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Repository for managing saved connection profiles.
///
/// Connection metadata (name, host, port, type) is stored in memory.
/// Credentials (passwords, private keys) are stored in [FlutterSecureStorage]
/// using the platform keychain/keystore.

@ProviderFor(ConnectionRepository)
final connectionRepositoryProvider = ConnectionRepositoryProvider._();

/// Repository for managing saved connection profiles.
///
/// Connection metadata (name, host, port, type) is stored in memory.
/// Credentials (passwords, private keys) are stored in [FlutterSecureStorage]
/// using the platform keychain/keystore.
final class ConnectionRepositoryProvider
    extends $NotifierProvider<ConnectionRepository, List<ConnectionProfile>> {
  /// Repository for managing saved connection profiles.
  ///
  /// Connection metadata (name, host, port, type) is stored in memory.
  /// Credentials (passwords, private keys) are stored in [FlutterSecureStorage]
  /// using the platform keychain/keystore.
  ConnectionRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'connectionRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$connectionRepositoryHash();

  @$internal
  @override
  ConnectionRepository create() => ConnectionRepository();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(List<ConnectionProfile> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<List<ConnectionProfile>>(value),
    );
  }
}

String _$connectionRepositoryHash() =>
    r'ba3f17b00eddb65ae1148e0f8ee96b873514524c';

/// Repository for managing saved connection profiles.
///
/// Connection metadata (name, host, port, type) is stored in memory.
/// Credentials (passwords, private keys) are stored in [FlutterSecureStorage]
/// using the platform keychain/keystore.

abstract class _$ConnectionRepository
    extends $Notifier<List<ConnectionProfile>> {
  List<ConnectionProfile> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<List<ConnectionProfile>, List<ConnectionProfile>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<List<ConnectionProfile>, List<ConnectionProfile>>,
              List<ConnectionProfile>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
