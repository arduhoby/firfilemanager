// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'file_operations_actions.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Actions provider that bridges UI interactions (context menu, dialogs)
/// with the [FileOperationsService].
///
/// Handles clipboard operations, rename/delete/new folder dialogs,
/// and properties display.

@ProviderFor(FileOperationsActions)
final fileOperationsActionsProvider = FileOperationsActionsProvider._();

/// Actions provider that bridges UI interactions (context menu, dialogs)
/// with the [FileOperationsService].
///
/// Handles clipboard operations, rename/delete/new folder dialogs,
/// and properties display.
final class FileOperationsActionsProvider
    extends $NotifierProvider<FileOperationsActions, void> {
  /// Actions provider that bridges UI interactions (context menu, dialogs)
  /// with the [FileOperationsService].
  ///
  /// Handles clipboard operations, rename/delete/new folder dialogs,
  /// and properties display.
  FileOperationsActionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'fileOperationsActionsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$fileOperationsActionsHash();

  @$internal
  @override
  FileOperationsActions create() => FileOperationsActions();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$fileOperationsActionsHash() =>
    r'563d3df836e1e47e4e88ac8c08c645e9adea796e';

/// Actions provider that bridges UI interactions (context menu, dialogs)
/// with the [FileOperationsService].
///
/// Handles clipboard operations, rename/delete/new folder dialogs,
/// and properties display.

abstract class _$FileOperationsActions extends $Notifier<void> {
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
