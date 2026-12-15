import 'package:flutter/foundation.dart';

/// Tek bir istemci IP'sinden gelen eşzamanlı istekleri tek bir
/// aktif bağlantı girişine indirger. İlk istek başladığında bağlantı
/// eklendi bildirilir; o IP'den devam eden son istek bittiğinde
/// bağlantı kapanır bildirilir.
class IpClientTracker {
  IpClientTracker({required this.onClientConnection});

  final void Function(String clientIp, bool connected) onClientConnection;
  final Map<String, int> _active = {};

  @visibleForTesting
  Map<String, int> get activeCounts => Map.unmodifiable(_active);

  void trackStart(String ip) {
    final count = _active[ip] ?? 0;
    _active[ip] = count + 1;
    if (count == 0) onClientConnection(ip, true);
  }

  void trackEnd(String ip) {
    final count = _active[ip] ?? 0;
    if (count <= 1) {
      _active.remove(ip);
      onClientConnection(ip, false);
    } else {
      _active[ip] = count - 1;
    }
  }
}