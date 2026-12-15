import 'dart:io';

import 'package:fir_file_manager/core/network/local_ip_addresses.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('returns IPv4 non-loopback addresses in order', () async {
    final result = await localIpv4Addresses(
      listAddresses: () async => [
        InternetAddress('192.168.1.10'),
        InternetAddress('fe80::1', type: InternetAddressType.IPv6),
        InternetAddress('10.0.0.25'),
        InternetAddress('127.0.0.1'),
        InternetAddress('::1', type: InternetAddressType.IPv6),
      ],
    );

    expect(result, ['192.168.1.10', '10.0.0.25']);
  });

  test('falls back to loopback when no usable address is found', () async {
    final result = await localIpv4Addresses(
      listAddresses: () async => [
        InternetAddress('127.0.0.1'),
        InternetAddress('::1', type: InternetAddressType.IPv6),
      ],
    );

    expect(result, ['127.0.0.1']);
  });

  test('falls back to loopback when enumeration throws', () async {
    final result = await localIpv4Addresses(
      listAddresses: () async => throw const SocketException('boom'),
    );

    expect(result, ['127.0.0.1']);
  });
}