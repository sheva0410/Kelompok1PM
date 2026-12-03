import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_tps/data/mock_api.dart';
import 'package:smart_tps/data/models.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('login dengan password salah ditolak', () async {
    final api = MockApi();
    expect(() => api.login('pengelola', 'salah'), throwsA(isA<ApiException>()));
  });

  test('status TPS mengikuti node aktif dengan tingkat tertinggi', () async {
    final api = MockApi();
    await api.login('pengelola', 'pengelola123');
    final st = await api.getStatus();
    expect(st.nodes, hasLength(4));
    final active = st.nodes.where((n) => n.active);
    expect(st.level, active.map((n) => n.level!).reduce((a, b) => a > b ? a : b));
    // Skenario contoh: N3 terputus 9 menit lalu
    expect(st.node('N3')!.active, isFalse);
  });

  test('warga hanya melihat laporannya sendiri', () async {
    final api = MockApi();
    await api.login('warga', 'warga123');
    final reports = await api.getReports();
    expect(reports, isNotEmpty);
    expect(reports.every((r) => r.pelapor == 'warga'), isTrue);
  });

  test('tanpa login, laporan meminta masuk lagi', () async {
    final api = MockApi();
    expect(api.getReports(), throwsA(isA<ApiException>().having((e) => e.auth, 'auth', true)));
  });
}
