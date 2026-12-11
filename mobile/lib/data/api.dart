import 'http_api.dart';
import 'models.dart';

/// Daftar fungsi yang dipakai halaman, sesuai endpoint di web/backend/monitor/urls.py.
/// Aplikasi memakai [HttpApi]; tes memakai `MockApi` (data contoh).
///
/// Error validasi dilempar sebagai [ApiException] dengan `fields` berisi pesan per kolom.
abstract interface class SmartTpsApi {
  /// Muat sesi tersimpan. Mengembalikan pengguna yang masih login, atau `null`.
  Future<User?> restoreSession();

  /// POST /api/auth/login
  Future<User> login(String username, String password);

  /// POST /api/auth/register: akun warga baru, langsung masuk.
  Future<User> register({required String username, required String email, required String password});

  Future<void> logout();

  /// PUT /api/auth/password. Kolom error: `old`, `new`.
  Future<void> changePassword(String oldPassword, String newPassword);

  /// PUT /api/auth/profile. Kolom error: `email`.
  Future<User> updateEmail(String email);

  /// GET /api/status
  Future<TpsStatus> getStatus();

  /// GET /api/nodes/{id}/readings?from=&to= (maksimal 7 hari)
  Future<List<Reading>> getReadings(String nodeId, DateTime from, DateTime to);

  /// GET /api/notifications?hours=
  Future<List<AppNotification>> getNotifications({int hours = 6});

  /// GET /api/reports (pengelola: semua laporan, warga: laporannya sendiri)
  Future<List<Report>> getReports();

  /// POST /api/reports (warga). Kolom error: `felt`, `text`.
  Future<Report> createReport({required int felt, String? node, required String text, String? photo});

  /// PATCH /api/reports/{id} (pengelola, admin)
  Future<Report> updateReport(int id, ReportStatus status);

  /// POST /api/sus: satu jawaban kuesioner. Kolom error: `kode`, `peran`, `answers`.
  Future<SusResponse> submitSus({required String kode, required String peran, required String platform, required List<int> answers});

  /// GET /api/sus: semua jawaban, urut dari yang pertama (admin).
  Future<List<SusResponse>> getSusResponses();

  /// DELETE /api/sus/{id} (admin)
  Future<void> deleteSus(int id);

  /* ---------- node (Kelola node, admin) ---------- */

  /// GET /api/nodes
  Future<List<NodeInfo>> getNodes();

  /// POST /api/nodes: daftarkan node baru tanpa mengubah kode server (NFR-07).
  /// Kolom error: `id`, `nama`, `x`, `y`.
  Future<void> addNode({required String id, required String nama, required double x, required double y});

  /// PUT /api/nodes/{id}: ubah nama lokasi. Kolom error: `nama`.
  Future<void> updateNode(String id, String nama);

  /// DELETE /api/nodes/{id}
  Future<void> deleteNode(String id);

  /// PUT /api/nodes/{id}: posisi pada denah, dalam meter.
  Future<void> saveNodePositions(List<({String id, double x, double y})> list);

  /// PUT /api/nodes/{id}/r0: catat sembilan nilai R0 (kΩ) dari Serial Monitor ESP32 (NFR-09).
  Future<void> saveR0(String id, List<double> values);

  /// DELETE /api/nodes/{id}/readings: hapus histori (admin).
  Future<void> deleteReadings(String id);

  /// GET /api/export?node=&from=&to=: histori dalam CSV (pengelola, admin).
  Future<CsvFile> exportCsv(String nodeId, DateTime from, DateTime to);

  /* ---------- akun (admin) ---------- */

  /// GET /api/accounts
  Future<List<User>> getAccounts();

  /// POST /api/accounts. Kolom error: `username`, `email`, `password`, `role`.
  Future<void> addAccount({required String username, required String email, required String password, required Role role});

  /// DELETE /api/accounts/{username}
  Future<void> deleteAccount(String username);
}

/// Pengaturan khusus data contoh (bagian "Data contoh" di Kelola node).
/// Backend sungguhan tidak mengimplementasikan ini, jadi halaman memeriksa `api is MockControls`.
abstract interface class MockControls {
  List<String> get scenarios;
  int get scenario;
  Future<void> setScenario(int i);

  /// Hapus semua perubahan dan keluar.
  Future<void> reset();

  /// Simulasi server mati untuk menguji tampilan error. Tidak disimpan setelah aplikasi ditutup.
  bool get simError;
  set simError(bool on);
}

/// Tes menggantinya dengan `MockApi()`.
SmartTpsApi api = HttpApi();
