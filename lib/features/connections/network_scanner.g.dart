// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'network_scanner.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Scans the local network for FTP/SFTP/WebDAV services.
///
/// Uses two approaches:
/// 1. Port scanning on common ports (21, 22, 8080, 443) for local IP range
/// 2. mDNS/Bonjour discovery (via bonsoir package — Sprint 4)

@ProviderFor(NetworkScanner)
final networkScannerProvider = NetworkScannerProvider._();

/// Scans the local network for FTP/SFTP/WebDAV services.
///
/// Uses two approaches:
/// 1. Port scanning on common ports (21, 22, 8080, 443) for local IP range
/// 2. mDNS/Bonjour discovery (via bonsoir package — Sprint 4)
final class NetworkScannerProvider
    extends $NotifierProvider<NetworkScanner, List<DiscoveredService>> {
  /// Scans the local network for FTP/SFTP/WebDAV services.
  ///
  /// Uses two approaches:
  /// 1. Port scanning on common ports (21, 22, 8080, 443) for local IP range
  /// 2. mDNS/Bonjour discovery (via bonsoir package — Sprint 4)
  NetworkScannerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'networkScannerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$networkScannerHash();

  @$internal
  @override
  NetworkScanner create() => NetworkScanner();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(List<DiscoveredService> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<List<DiscoveredService>>(value),
    );
  }
}

String _$networkScannerHash() => r'8a2309260aa49c8c5059db678737b0f1aadf02ca';

/// Scans the local network for FTP/SFTP/WebDAV services.
///
/// Uses two approaches:
/// 1. Port scanning on common ports (21, 22, 8080, 443) for local IP range
/// 2. mDNS/Bonjour discovery (via bonsoir package — Sprint 4)

abstract class _$NetworkScanner extends $Notifier<List<DiscoveredService>> {
  List<DiscoveredService> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<List<DiscoveredService>, List<DiscoveredService>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<List<DiscoveredService>, List<DiscoveredService>>,
              List<DiscoveredService>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
