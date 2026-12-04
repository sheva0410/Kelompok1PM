import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/api.dart';
import 'data/models.dart';

/// Status yang dipakai banyak halaman: pengguna yang login dan pilihan tema.
class AppState extends ChangeNotifier {
  static const _themeKey = 'smarttps_theme';

  User? user;
  ThemeMode themeMode = ThemeMode.system;
  bool ready = false;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    themeMode = ThemeMode.values.byName(prefs.getString(_themeKey) ?? 'system');
    user = await api.restoreSession();
    ready = true;
    notifyListeners();
  }

  Future<void> login(String username, String password) async {
    user = await api.login(username, password);
    notifyListeners();
  }

  /// Daftar akun warga lalu langsung masuk. Halaman Daftar ditutup supaya menu utama tampil.
  Future<void> register({required String username, required String email, required String password}) async {
    final u = await api.register(username: username, email: email, password: password);
    navigatorKey.currentState?.popUntil((r) => r.isFirst);
    user = u;
    notifyListeners();
  }

  Future<void> updateEmail(String email) async {
    user = await api.updateEmail(email);
    notifyListeners();
  }

  /// Keluar. Halaman yang terbuka (misalnya Profil) ditutup dulu supaya halaman masuk tampil.
  Future<void> logout() async {
    await api.logout();
    navigatorKey.currentState?.popUntil((r) => r.isFirst);
    user = null;
    notifyListeners();
  }

  Future<void> setTheme(ThemeMode mode) async {
    themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, mode.name);
  }

  /// Dipanggil saat API membalas "sesi berakhir": tutup halaman yang terbuka, kembali ke halaman masuk.
  void sessionExpired() {
    navigatorKey.currentState?.popUntil((r) => r.isFirst);
    user = null;
    notifyListeners();
  }
}

final appState = AppState();
final navigatorKey = GlobalKey<NavigatorState>();

/// Naik setiap kali laporan dibuat atau diubah. Dashboard dan tab Laporan mendengarkan
/// nilai ini supaya ikut memuat ulang.
final reportsVersion = ValueNotifier<int>(0);

/// Naik setiap kali admin mengubah node atau data contoh, supaya Beranda ikut memuat ulang.
final nodesVersion = ValueNotifier<int>(0);

/// Simulasi gangguan server sedang aktif (diatur di Kelola node). Menu utama menampilkan pita peringatan.
final simErrorOn = ValueNotifier<bool>(false);

/// Diisi dari Profil ("Tampilkan panduan lagi"); Beranda menampilkan panduan saat nilainya naik.
final tourRequest = ValueNotifier<int>(0);

/// Ambil pesan error untuk satu kolom formulir dari [ApiException.fields].
String? fieldError(Object? e, String field) => e is ApiException ? e.fields[field] : null;

/// `true` bila error berarti sesi habis. Pengguna sudah diarahkan ke halaman masuk.
bool handleAuthError(Object e) {
  if (e is ApiException && e.auth) {
    appState.sessionExpired();
    return true;
  }
  return false;
}

/// Pesan error yang aman ditampilkan ke pengguna.
String errorText(Object e) => e is ApiException ? e.message : 'Terjadi kesalahan. Coba lagi.';
