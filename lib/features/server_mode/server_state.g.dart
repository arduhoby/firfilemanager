// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'server_state.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(ServerState)
final serverStateProvider = ServerStateProvider._();

final class ServerStateProvider
    extends $NotifierProvider<ServerState, ServerConfigState> {
  ServerStateProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'serverStateProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$serverStateHash();

  @$internal
  @override
  ServerState create() => ServerState();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ServerConfigState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ServerConfigState>(value),
    );
  }
}

String _$serverStateHash() => r'd03ad9773ece5184826688b0529b201c25fadf74';

abstract class _$ServerState extends $Notifier<ServerConfigState> {
  ServerConfigState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<ServerConfigState, ServerConfigState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ServerConfigState, ServerConfigState>,
              ServerConfigState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
