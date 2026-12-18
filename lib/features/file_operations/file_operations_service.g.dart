// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'file_operations_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Service that executes file operations (copy, move, delete, rename, mkdir)
/// and updates the [OperationProgress] state.
///
/// All operations are async and report progress via [OperationProgress] provider.
/// Operations can be cancelled via [CancelToken].

@ProviderFor(FileOperationsService)
final fileOperationsServiceProvider = FileOperationsServiceProvider._();

/// Service that executes file operations (copy, move, delete, rename, mkdir)
/// and updates the [OperationProgress] state.
///
/// All operations are async and report progress via [OperationProgress] provider.
/// Operations can be cancelled via [CancelToken].
final class FileOperationsServiceProvider
    extends $NotifierProvider<FileOperationsService, void> {
  /// Service that executes file operations (copy, move, delete, rename, mkdir)
  /// and updates the [OperationProgress] state.
  ///
  /// All operations are async and report progress via [OperationProgress] provider.
  /// Operations can be cancelled via [CancelToken].
  FileOperationsServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'fileOperationsServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$fileOperationsServiceHash();

  @$internal
  @override
  FileOperationsService create() => FileOperationsService();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$fileOperationsServiceHash() =>
    r'85e8a15c1a9794f5899059029c6d12828cd6fd9b';

/// Service that executes file operations (copy, move, delete, rename, mkdir)
/// and updates the [OperationProgress] state.
///
/// All operations are async and report progress via [OperationProgress] provider.
/// Operations can be cancelled via [CancelToken].

abstract class _$FileOperationsService extends $Notifier<void> {
  void build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<void, void>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<void, void>,
              void,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
