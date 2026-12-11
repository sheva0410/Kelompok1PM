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

  test('daftar akun warga lalu bisa masuk lagi; username dobel ditolak', () async {
    final api = MockApi();
    final u = await api.register(username: 'budi_01', email: 'budi@contoh.id', password: 'rahasia123');
    expect(u.role, Role.warga);
    await api.logout();
    expect((await api.login('budi_01', 'rahasia123')).username, 'budi_01');
    await expectLater(
      api.register(username: 'budi_01', email: 'lain@contoh.id', password: 'rahasia123'),
      throwsA(isA<ApiException>().having((e) => e.fields['username'], 'username', 'Username sudah dipakai.')),
    );
  });

  test('warga kirim laporan, pengelola ubah status', () async {
    final api = MockApi();
    await api.login('warga', 'warga123');
    await expectLater(api.createReport(felt: 1, text: 'pendek'), throwsA(isA<ApiException>()));
    final rep = await api.createReport(felt: 2, node: 'N2', text: 'Bau menyengat dari arah gerbang sejak pagi.');
    expect(rep.status, ReportStatus.baru);
    await expectLater(api.updateReport(rep.id, ReportStatus.selesai), throwsA(isA<ApiException>().having((e) => e.forbidden, 'forbidden', isTrue)));

    await api.login('pengelola', 'pengelola123');
    final upd = await api.updateReport(rep.id, ReportStatus.diproses);
    expect(upd.status, ReportStatus.diproses);
    expect(upd.by, 'pengelola');
    expect((await api.updateReport(rep.id, ReportStatus.baru)).by, isNull);
  });

  test('ganti password dan email memakai aturan web', () async {
    final api = MockApi();
    await api.login('warga', 'warga123');
    await expectLater(api.changePassword('salah', 'barubaru123'), throwsA(isA<ApiException>()));
    await expectLater(api.changePassword('warga123', 'warga123'), throwsA(isA<ApiException>()));
    await api.changePassword('warga123', 'barubaru123');
    await api.logout();
    expect(() => api.login('warga', 'warga123'), throwsA(isA<ApiException>()));
    await api.login('warga', 'barubaru123');
    await expectLater(api.updateEmail('admin@contoh.id'), throwsA(isA<ApiException>()));
    expect((await api.updateEmail('warga.baru@contoh.id')).email, 'warga.baru@contoh.id');
  });

  test('skor SUS sesuai rumus Lampiran F', () async {
    expect(susScore(List.filled(10, 3)), 50);
    expect(susScore([5, 1, 5, 1, 5, 1, 5, 1, 5, 1]), 100);
    final api = MockApi();
    await api.login('pengelola', 'pengelola123');
    final rec = await api.submitSus(kode: 'P01', peran: 'Pengelola TPS', platform: 'Aplikasi mobile', answers: [4, 2, 4, 2, 4, 2, 4, 2, 4, 2]);
    expect(rec.score, 75);
    // Rekap hanya untuk admin
    await expectLater(api.getSusResponses(), throwsA(isA<ApiException>().having((e) => e.forbidden, 'forbidden', isTrue)));
    await api.login('admin', 'admin123');
    expect((await api.getSusResponses()).single.kode, 'P01');
    await api.deleteSus(rec.id);
    expect(await api.getSusResponses(), isEmpty);
  });

  test('histori 7 hari diterima, lebih dari 7 hari ditolak', () async {
    final api = MockApi();
    await api.login('pengelola', 'pengelola123');
    final to = DateTime.now();
    final rs = await api.getReadings('N1', to.subtract(const Duration(days: 7)), to);
    expect(rs, isNotEmpty);
    expect(() => api.getReadings('N1', to.subtract(const Duration(days: 8)), to), throwsA(isA<ApiException>()));
  });

  test('admin daftarkan node baru: tampil Belum ada data, lalu bisa dihapus', () async {
    final api = MockApi();
    await api.login('admin', 'admin123');
    await expectLater(api.addNode(id: 'X1', nama: 'ab', x: 30, y: 2), throwsA(isA<ApiException>().having((e) => e.fields.keys.toSet(), 'fields', {'id', 'nama', 'x'})));
    await api.addNode(id: 'n5', nama: 'Sisi utara, dekat pintu samping', x: 13, y: 1.5);
    final st = await api.getStatus();
    expect(st.nodes, hasLength(5));
    expect(st.node('N5')!.noData, isTrue);
    expect(await api.getReadings('N5', DateTime.now().subtract(const Duration(hours: 1)), DateTime.now()), isEmpty);
    await api.saveR0('N5', List.filled(9, 10.0));
    expect((await api.getNodes()).last.r0, hasLength(9));
    await api.deleteNode('N5');
    expect((await api.getStatus()).nodes, hasLength(4));
  });

  test('posisi node, hapus histori, ekspor CSV', () async {
    final api = MockApi();
    await api.login('admin', 'admin123');
    await api.saveNodePositions([(id: 'N1', x: 6.5, y: 2.0)]);
    expect((await api.getStatus()).node('N1')!.x, 6.5);
    final to = DateTime.now(), from = to.subtract(const Duration(hours: 1));
    final csv = await api.exportCsv('N1', from, to);
    expect(csv.rows, greaterThan(50));
    expect(csv.text.split('\n').first, startsWith('waktu,node,mq2'));
    await api.deleteReadings('N1');
    expect(await api.getReadings('N1', from, to), isEmpty);
    // Warga tidak boleh mengekspor
    await api.login('warga', 'warga123');
    await expectLater(api.exportCsv('N2', from, to), throwsA(isA<ApiException>()));
  });

  test('admin tambah dan hapus akun; akun sendiri tidak bisa dihapus', () async {
    final api = MockApi();
    await api.login('admin', 'admin123');
    await api.addAccount(username: 'petugas1', email: 'petugas1@contoh.id', password: 'rahasia123', role: Role.pengelola);
    expect((await api.getAccounts()).map((a) => a.username), contains('petugas1'));
    await expectLater(api.deleteAccount('admin'), throwsA(isA<ApiException>()));
    await api.deleteAccount('petugas1');
    expect((await api.getAccounts()).map((a) => a.username), isNot(contains('petugas1')));
  });

  test('simulasi server mati membuat permintaan gagal', () async {
    final api = MockApi();
    await api.login('admin', 'admin123');
    api.simError = true;
    await expectLater(api.getStatus(), throwsA(isA<ApiException>().having((e) => e.network, 'network', isTrue)));
    api.simError = false;
    expect((await api.getStatus()).nodes, hasLength(4));
  });

  test('ganti skenario mempertahankan akun', () async {
    final api = MockApi();
    await api.register(username: 'sari', email: 'sari@contoh.id', password: 'rahasia123');
    await api.setScenario(1);
    expect(api.scenario, 1);
    await api.logout();
    expect((await api.login('sari', 'rahasia123')).username, 'sari');
    // "Pagi normal": semua node aktif dan tidak ada yang Tinggi
    final st = await api.getStatus();
    expect(st.nodes.every((n) => n.active), isTrue);
  });

  test('laporan membawa tingkat sensor saat itu', () async {
    final api = MockApi();
    await api.login('pengelola', 'pengelola123');
    final r = await api.getReports();
    expect(r.firstWhere((x) => x.id == 147).sensorLevel, isNotNull);
    expect(r.firstWhere((x) => x.id == 145).sensorLevel, isNull); // titik tidak disebut
  });
}
