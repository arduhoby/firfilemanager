// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sync_repositories.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(SyncJobRepository)
final syncJobRepositoryProvider = SyncJobRepositoryProvider._();

final class SyncJobRepositoryProvider
    extends $NotifierProvider<SyncJobRepository, List<SyncJob>> {
  SyncJobRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'syncJobRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$syncJobRepositoryHash();

  @$internal
  @override
  SyncJobRepository create() => SyncJobRepository();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(List<SyncJob> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<List<SyncJob>>(value),
    );
  }
}

String _$syncJobRepositoryHash() => r'2ac7db0c79c549f6eaacee7ed4a8a95e85c0abfb';

abstract class _$SyncJobRepository extends $Notifier<List<SyncJob>> {
  List<SyncJob> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<List<SyncJob>, List<SyncJob>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<List<SyncJob>, List<SyncJob>>,
              List<SyncJob>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

@ProviderFor(SyncHistoryRepository)
final syncHistoryRepositoryProvider = SyncHistoryRepositoryProvider._();

final class SyncHistoryRepositoryProvider
    extends $NotifierProvider<SyncHistoryRepository, List<SyncRunReport>> {
  SyncHistoryRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'syncHistoryRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$syncHistoryRepositoryHash();

  @$internal
  @override
  SyncHistoryRepository create() => SyncHistoryRepository();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(List<SyncRunReport> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<List<SyncRunReport>>(value),
    );
  }
}

String _$syncHistoryRepositoryHash() =>
    r'fd90fdc5350e513f9f0048f2b14fef0a06df73d5';

abstract class _$SyncHistoryRepository extends $Notifier<List<SyncRunReport>> {
  List<SyncRunReport> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<List<SyncRunReport>, List<SyncRunReport>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<List<SyncRunReport>, List<SyncRunReport>>,
              List<SyncRunReport>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
