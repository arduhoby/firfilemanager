// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'recent_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Service to manage recent apps, folders, and files.

@ProviderFor(RecentService)
final recentServiceProvider = RecentServiceProvider._();

/// Service to manage recent apps, folders, and files.
final class RecentServiceProvider
    extends $NotifierProvider<RecentService, RecentState> {
  /// Service to manage recent apps, folders, and files.
  RecentServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'recentServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$recentServiceHash();

  @$internal
  @override
  RecentService create() => RecentService();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RecentState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RecentState>(value),
    );
  }
}

String _$recentServiceHash() => r'1ff8471f12506396aec283d376582f6610a42edb';

/// Service to manage recent apps, folders, and files.

abstract class _$RecentService extends $Notifier<RecentState> {
  RecentState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<RecentState, RecentState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<RecentState, RecentState>,
              RecentState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
