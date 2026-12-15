// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'api_keys_repository.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Repository for managing cloud OAuth2 Client IDs and Secrets

@ProviderFor(ApiKeysRepository)
final apiKeysRepositoryProvider = ApiKeysRepositoryProvider._();

/// Repository for managing cloud OAuth2 Client IDs and Secrets
final class ApiKeysRepositoryProvider
    extends
        $NotifierProvider<ApiKeysRepository, Map<String, ApiKeyCredentials>> {
  /// Repository for managing cloud OAuth2 Client IDs and Secrets
  ApiKeysRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'apiKeysRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$apiKeysRepositoryHash();

  @$internal
  @override
  ApiKeysRepository create() => ApiKeysRepository();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Map<String, ApiKeyCredentials> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Map<String, ApiKeyCredentials>>(
        value,
      ),
    );
  }
}

String _$apiKeysRepositoryHash() => r'9ed8f4c90253a52f9b45d8e5f5d8fad9fc62f204';

/// Repository for managing cloud OAuth2 Client IDs and Secrets

abstract class _$ApiKeysRepository
    extends $Notifier<Map<String, ApiKeyCredentials>> {
  Map<String, ApiKeyCredentials> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref
            as $Ref<
              Map<String, ApiKeyCredentials>,
              Map<String, ApiKeyCredentials>
            >;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<
                Map<String, ApiKeyCredentials>,
                Map<String, ApiKeyCredentials>
              >,
              Map<String, ApiKeyCredentials>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
