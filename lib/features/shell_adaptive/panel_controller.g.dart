// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'panel_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(PanelController)
final panelControllerProvider = PanelControllerProvider._();

final class PanelControllerProvider
    extends $NotifierProvider<PanelController, void> {
  PanelControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'panelControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$panelControllerHash();

  @$internal
  @override
  PanelController create() => PanelController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$panelControllerHash() => r'bea9cbbe45ca58a4cf94c107326f3a90cf6c9683';

abstract class _$PanelController extends $Notifier<void> {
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
