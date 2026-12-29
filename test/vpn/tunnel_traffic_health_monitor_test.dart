import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/vpn/tunnel_traffic_health_monitor.dart';

void main() {
  test('suspects a stall after a sustained flat traffic counter', () {
    final monitor = TunnelTrafficHealthMonitor(stallAfter: const Duration(seconds: 10));
    final start = DateTime.utc(2026, 12, 29);
    TunnelTrafficHealth sample(int seconds, int down) => monitor.observe(
      at: start.add(Duration(seconds: seconds)),
      connected: true, statsAvailable: true,
      uploadTotal: 100, downloadTotal: down,
    );
    expect(sample(0, 0), TunnelTrafficHealth.awaitingSamples);
    expect(sample(9, 0), TunnelTrafficHealth.awaitingSamples);
    expect(sample(10, 0), TunnelTrafficHealth.suspectedStall);
    expect(sample(11, 40), TunnelTrafficHealth.flowing);
    expect(sample(12, 40), TunnelTrafficHealth.awaitingSamples);
  });

  test('disconnected or unavailable counters reset stall suspicion', () {
    final monitor = TunnelTrafficHealthMonitor(stallAfter: const Duration(seconds: 1));
    final t = DateTime.utc(2026);
    TunnelTrafficHealth sample(int seconds, {bool connected = true, bool available = true}) =>
        monitor.observe(at: t.add(Duration(seconds: seconds)),
          connected: connected, statsAvailable: available,
          uploadTotal: 0, downloadTotal: 0);
    sample(0);
    expect(sample(2), TunnelTrafficHealth.suspectedStall);
    expect(sample(3, connected: false), TunnelTrafficHealth.awaitingSamples);
    expect(sample(4), TunnelTrafficHealth.awaitingSamples);
    expect(sample(5, available: false), TunnelTrafficHealth.awaitingSamples);
  });

  test('counter rollover and clock regression do not trigger false stall', () {
    final monitor = TunnelTrafficHealthMonitor(stallAfter: const Duration(seconds: 5));
    final t = DateTime.utc(2026);
    TunnelTrafficHealth sample(int seconds, int count) =>
        monitor.observe(at: t.add(Duration(seconds: seconds)),
          connected: true, statsAvailable: true,
          uploadTotal: count, downloadTotal: count);
    expect(sample(0, 100), TunnelTrafficHealth.awaitingSamples);
    expect(sample(10, 0), TunnelTrafficHealth.awaitingSamples);
    expect(sample(9, 0), TunnelTrafficHealth.awaitingSamples);
  });
}
