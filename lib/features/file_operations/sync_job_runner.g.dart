// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sync_job_runner.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(SyncJobRunner)
final syncJobRunnerProvider = SyncJobRunnerProvider._();

final class SyncJobRunnerProvider
    extends $NotifierProvider<SyncJobRunner, Set<String>> {
  SyncJobRunnerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'syncJobRunnerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$syncJobRunnerHash();

  @$internal
  @override
  SyncJobRunner create() => SyncJobRunner();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Set<String> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Set<String>>(value),
    );
  }
}

String _$syncJobRunnerHash() => r'1753d99b11e186690a470d43b7a585c7476d6503';

abstract class _$SyncJobRunner extends $Notifier<Set<String>> {
  Set<String> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<Set<String>, Set<String>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<Set<String>, Set<String>>,
              Set<String>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
