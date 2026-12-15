// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'file_open_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Service for opening files with the system default application.
///
/// Uses platform-specific commands:
/// - macOS: `open`
/// - Windows: `start`
/// - Linux: `xdg-open`

@ProviderFor(FileOpenService)
final fileOpenServiceProvider = FileOpenServiceProvider._();

/// Service for opening files with the system default application.
///
/// Uses platform-specific commands:
/// - macOS: `open`
/// - Windows: `start`
/// - Linux: `xdg-open`
final class FileOpenServiceProvider
    extends $NotifierProvider<FileOpenService, void> {
  /// Service for opening files with the system default application.
  ///
  /// Uses platform-specific commands:
  /// - macOS: `open`
  /// - Windows: `start`
  /// - Linux: `xdg-open`
  FileOpenServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'fileOpenServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$fileOpenServiceHash();

  @$internal
  @override
  FileOpenService create() => FileOpenService();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$fileOpenServiceHash() => r'a9b11911bdcd8a059f43f1dcbb181b81f6610c4b';

/// Service for opening files with the system default application.
///
/// Uses platform-specific commands:
/// - macOS: `open`
/// - Windows: `start`
/// - Linux: `xdg-open`

abstract class _$FileOpenService extends $Notifier<void> {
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
