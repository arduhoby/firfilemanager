// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'file_operations_state.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(PanelWorkspace)
final panelWorkspaceProvider = PanelWorkspaceProvider._();

final class PanelWorkspaceProvider
    extends $NotifierProvider<PanelWorkspace, PanelWorkspaceState> {
  PanelWorkspaceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'panelWorkspaceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$panelWorkspaceHash();

  @$internal
  @override
  PanelWorkspace create() => PanelWorkspace();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PanelWorkspaceState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PanelWorkspaceState>(value),
    );
  }
}

String _$panelWorkspaceHash() => r'e342f4cf17270f7f7714e29e5fa95319df78b2ca';

abstract class _$PanelWorkspace extends $Notifier<PanelWorkspaceState> {
  PanelWorkspaceState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<PanelWorkspaceState, PanelWorkspaceState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<PanelWorkspaceState, PanelWorkspaceState>,
              PanelWorkspaceState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

@ProviderFor(FileClipboard)
final fileClipboardProvider = FileClipboardProvider._();

final class FileClipboardProvider
    extends $NotifierProvider<FileClipboard, ClipboardState?> {
  FileClipboardProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'fileClipboardProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$fileClipboardHash();

  @$internal
  @override
  FileClipboard create() => FileClipboard();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ClipboardState? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ClipboardState?>(value),
    );
  }
}

String _$fileClipboardHash() => r'888d04a23bd5c022d0684bc9cec2d7919906aedb';

abstract class _$FileClipboard extends $Notifier<ClipboardState?> {
  ClipboardState? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<ClipboardState?, ClipboardState?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ClipboardState?, ClipboardState?>,
              ClipboardState?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

@ProviderFor(OperationProgress)
final operationProgressProvider = OperationProgressProvider._();

final class OperationProgressProvider
    extends $NotifierProvider<OperationProgress, TransferProgress?> {
  OperationProgressProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'operationProgressProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$operationProgressHash();

  @$internal
  @override
  OperationProgress create() => OperationProgress();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(TransferProgress? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<TransferProgress?>(value),
    );
  }
}

String _$operationProgressHash() => r'3af01c0ce4daebb09d2ce2b36eb6dddb821eac2a';

abstract class _$OperationProgress extends $Notifier<TransferProgress?> {
  TransferProgress? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<TransferProgress?, TransferProgress?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<TransferProgress?, TransferProgress?>,
              TransferProgress?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
