import 'package:fir_file_manager/core/server/ip_client_tracker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('single request reports one connect followed by one disconnect', () {
    final events = <String>[];
    final tracker = IpClientTracker(
      onClientConnection: (ip, connected) => events.add('$ip:$connected'),
    );

    tracker.trackStart('10.0.0.1');
    expect(tracker.activeCounts, {'10.0.0.1': 1});
    expect(events, ['10.0.0.1:true']);

    tracker.trackEnd('10.0.0.1');
    expect(tracker.activeCounts, isEmpty);
    expect(events, ['10.0.0.1:true', '10.0.0.1:false']);
  });

  test('concurrent requests from the same ip report a single pair', () {
    final events = <String>[];
    final tracker = IpClientTracker(
      onClientConnection: (ip, connected) => events.add('$ip:$connected'),
    );

    tracker.trackStart('10.0.0.1');
    tracker.trackStart('10.0.0.1');
    tracker.trackStart('10.0.0.1');
    expect(events, ['10.0.0.1:true']);
    expect(tracker.activeCounts, {'10.0.0.1': 3});

    tracker.trackEnd('10.0.0.1');
    expect(events, ['10.0.0.1:true']);
    tracker.trackEnd('10.0.0.1');
    expect(events, ['10.0.0.1:true']);
    tracker.trackEnd('10.0.0.1');
    expect(events, ['10.0.0.1:true', '10.0.0.1:false']);
    expect(tracker.activeCounts, isEmpty);
  });

  test('independent ips are tracked separately', () {
    final events = <String>[];
    final tracker = IpClientTracker(
      onClientConnection: (ip, connected) => events.add('$ip:$connected'),
    );

    tracker.trackStart('10.0.0.1');
    tracker.trackStart('10.0.0.2');
    tracker.trackEnd('10.0.0.1');

    expect(events, ['10.0.0.1:true', '10.0.0.2:true', '10.0.0.1:false']);
    expect(tracker.activeCounts, {'10.0.0.2': 1});

    tracker.trackEnd('10.0.0.2');
    expect(tracker.activeCounts, isEmpty);
    expect(events.last, '10.0.0.2:false');
  });
}