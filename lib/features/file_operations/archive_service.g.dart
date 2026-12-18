// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'archive_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Service for compressing and extracting archives.
///
/// Supports:
/// - ZIP (create + extract)
/// - TAR (create + extract)
/// - TAR.GZ (create + extract)

@ProviderFor(ArchiveService)
final archiveServiceProvider = ArchiveServiceProvider._();

/// Service for compressing and extracting archives.
///
/// Supports:
/// - ZIP (create + extract)
/// - TAR (create + extract)
/// - TAR.GZ (create + extract)
final class ArchiveServiceProvider
    extends $NotifierProvider<ArchiveService, void> {
  /// Service for compressing and extracting archives.
  ///
  /// Supports:
  /// - ZIP (create + extract)
  /// - TAR (create + extract)
  /// - TAR.GZ (create + extract)
  ArchiveServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'archiveServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$archiveServiceHash();

  @$internal
  @override
  ArchiveService create() => ArchiveService();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$archiveServiceHash() => r'2031fbae22bdb4c7803a9577c6515d8436635b4f';

/// Service for compressing and extracting archives.
///
/// Supports:
/// - ZIP (create + extract)
/// - TAR (create + extract)
/// - TAR.GZ (create + extract)

abstract class _$ArchiveService extends $Notifier<void> {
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
