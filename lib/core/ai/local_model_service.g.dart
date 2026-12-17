// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'local_model_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(localModelService)
final localModelServiceProvider = LocalModelServiceProvider._();

final class LocalModelServiceProvider
    extends
        $FunctionalProvider<
          LocalModelService,
          LocalModelService,
          LocalModelService
        >
    with $Provider<LocalModelService> {
  LocalModelServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'localModelServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$localModelServiceHash();

  @$internal
  @override
  $ProviderElement<LocalModelService> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  LocalModelService create(Ref ref) {
    return localModelService(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(LocalModelService value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<LocalModelService>(value),
    );
  }
}

String _$localModelServiceHash() => r'1a067e216aea5a0bf2e0eacc91d0d58cfc606687';
