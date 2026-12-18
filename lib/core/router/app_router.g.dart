// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_router.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Application router configuration using go_router.
///
/// Uses a [ShellRoute] to wrap all routes with the adaptive shell (dual-pane
/// or category shell depending on screen size). This keeps the navigation
/// chrome persistent while the inner content changes.

@ProviderFor(appRouter)
final appRouterProvider = AppRouterProvider._();

/// Application router configuration using go_router.
///
/// Uses a [ShellRoute] to wrap all routes with the adaptive shell (dual-pane
/// or category shell depending on screen size). This keeps the navigation
/// chrome persistent while the inner content changes.

final class AppRouterProvider
    extends $FunctionalProvider<GoRouter, GoRouter, GoRouter>
    with $Provider<GoRouter> {
  /// Application router configuration using go_router.
  ///
  /// Uses a [ShellRoute] to wrap all routes with the adaptive shell (dual-pane
  /// or category shell depending on screen size). This keeps the navigation
  /// chrome persistent while the inner content changes.
  AppRouterProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appRouterProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appRouterHash();

  @$internal
  @override
  $ProviderElement<GoRouter> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  GoRouter create(Ref ref) {
    return appRouter(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(GoRouter value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<GoRouter>(value),
    );
  }
}

String _$appRouterHash() => r'1fb1c7b9510f25cb606fd0a90f25d244687c6726';
