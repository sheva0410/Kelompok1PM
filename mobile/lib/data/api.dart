import 'mock_api.dart';
import 'models.dart';

/// Daftar fungsi yang dipakai halaman. Setiap fungsi meniru satu endpoint REST
/// di proposal (Tabel 5.2), sama dengan `Api.*` di web/frontend/js/mock-api.js.
///
/// Saat backend siap, buat class baru (misalnya `HttpApi`) yang mengimplementasikan
/// interface ini dengan package `http`, lalu ganti isi [api] di bawah.
/// Halaman tidak perlu diubah.
abstract interface class SmartTpsApi {
  /// Muat sesi tersimpan. Mengembalikan pengguna yang masih login, atau `null`.
  Future<User?> restoreSession();

  /// POST /api/auth/login
  Future<User> login(String username, String password);

  Future<void> logout();

  /// GET /api/status
  Future<TpsStatus> getStatus();

  /// GET /api/nodes/{id}/readings?from=&to=
  Future<List<Reading>> getReadings(String nodeId, DateTime from, DateTime to);

  /// GET /api/notifications?hours=
  Future<List<AppNotification>> getNotifications({int hours = 6});

  /// GET /api/reports (pengelola: semua laporan, warga: laporannya sendiri)
  Future<List<Report>> getReports();
}

/// Satu-satunya tempat yang perlu diganti saat pindah ke backend sungguhan.
final SmartTpsApi api = MockApi();
