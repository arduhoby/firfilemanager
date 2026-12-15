import 'dart:io';

/// Lista ağ arabirimlerinin döngüsel olmayan IPv4 adreslerini döndürür.
/// Hiçbir adres bulunamazsa son çare olarak 127.0.0.1 kullanılır.
///
/// [listAddresses] test ortamında gerçek ağ arayüzüne bağımlılığı
/// kesmek için adres listesini enjekte edilebilir yapar.
Future<List<String>> localIpv4Addresses({
  Future<List<InternetAddress>> Function()? listAddresses,
}) async {
  final ips = <String>[];
  try {
    final all = listAddresses != null
        ? await listAddresses()
        : await NetworkInterface.list(
            type: InternetAddressType.IPv4,
            includeLoopback: true,
          ).then((interfaces) => [
            for (final interface in interfaces) ...interface.addresses,
          ]);
    for (final addr in all) {
      if (addr.type == InternetAddressType.IPv4 && !addr.isLoopback) {
        ips.add(addr.address);
      }
    }
  } catch (_) {}
  if (ips.isEmpty) ips.add('127.0.0.1');
  return ips;
}