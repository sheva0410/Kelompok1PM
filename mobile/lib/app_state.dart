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

  Future<void> logout() async {
    await api.logout();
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
