import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_tps/data/api.dart';
import 'package:smart_tps/data/mock_api.dart';
import 'package:smart_tps/data/models.dart';
import 'package:smart_tps/app_state.dart';
import 'package:smart_tps/pages/admin_page.dart';
import 'package:smart_tps/pages/akun_pages.dart';
import 'package:smart_tps/pages/home_shell.dart';
import 'package:smart_tps/pages/profil_page.dart';
import 'package:smart_tps/pages/lapor_page.dart';
import 'package:smart_tps/pages/laporan_page.dart';
import 'package:smart_tps/pages/node_page.dart';
import 'package:smart_tps/pages/notifikasi_page.dart';
import 'package:smart_tps/pages/register_page.dart';
import 'package:smart_tps/pages/sus_page.dart';
import 'package:smart_tps/theme/app_theme.dart';

/// Buka setiap halaman di layar HP kecil (360×740) dan pastikan tidak ada
/// error tata letak (teks keluar layar, overflow).
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    api = MockApi();
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
    // Muat huruf dari assets/fonts sekali di awal, supaya pemuatan huruf tidak
    // berjalan di tengah tes (sisa callback setelah halaman ditutup).
    for (final w in [FontWeight.w400, FontWeight.w500, FontWeight.w600, FontWeight.w700]) {
      GoogleFonts.ibmPlexSans(fontWeight: w);
      GoogleFonts.ibmPlexMono(fontWeight: w);
    }
    await GoogleFonts.pendingFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> open(WidgetTester t, Widget page, {Brightness b = Brightness.light}) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: buildTheme(b), home: page));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
  }

  Future<User> login(WidgetTester t, String u, String p) async {
    final user = (await t.runAsync(() => api.login(u, p)))!;
    appState.user = user;
    return user;
  }

  testWidgets('daftar', (t) async => open(t, const RegisterPage()));
  testWidgets('ganti password dan email', (t) async {
    await login(t, 'warga', 'warga123');
    await open(t, const GantiPasswordPage());
    await open(t, const UbahEmailPage(current: 'warga@contoh.id'));
  });
  testWidgets('formulir laporan', (t) async {
    await login(t, 'warga', 'warga123');
    await open(t, const LaporPage());
    await t.tap(find.text('Sangat menyengat'));
    await t.pump();
  });
  testWidgets('laporan pengelola: Proses', (t) async {
    await login(t, 'pengelola', 'pengelola123');
    await open(t, const LaporanPage(), b: Brightness.dark);
    expect(find.text('Proses'), findsWidgets);
    await t.tap(find.text('Proses').first);
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
  });
  testWidgets('laporkan bau (tab warga)', (t) async {
    await login(t, 'warga', 'warga123');
    await open(t, const LaporPage());
    await t.scrollUntilVisible(find.text('Laporan saya'), 400, scrollable: find.byType(Scrollable).first);
    expect(find.text('Laporan saya'), findsOneWidget);
  });
  testWidgets('kelola node (admin)', (t) async {
    await login(t, 'admin', 'admin123');
    await open(t, const AdminPage());
    await t.tap(find.text('Ubah posisi'));
    await t.pump();
    expect(find.text('Simpan posisi'), findsOneWidget);
    await t.drag(find.byType(ListView).first, const Offset(0, -4000));
    await t.pump();
  });
  testWidgets('kuesioner admin membuka rekap', (t) async {
    final u = await login(t, 'admin', 'admin123');
    await open(t, SusPage(user: u));
    expect(find.text('Rekap hasil'), findsOneWidget);
    expect(find.text('Belum ada jawaban'), findsOneWidget);
  });
  testWidgets('profil', (t) async {
    await login(t, 'pengelola', 'pengelola123');
    await open(t, const ProfilPage());
    expect(find.text('Tampilkan panduan lagi'), findsOneWidget);
  });
  testWidgets('menu per peran sama dengan web', (t) async {
    final w = await login(t, 'warga', 'warga123');
    await open(t, HomeShell(user: w));
    expect(find.text('Notifikasi'), findsNothing);
    expect(find.text('Laporkan bau'), findsWidgets);
    final a = await login(t, 'admin', 'admin123');
    await open(t, HomeShell(key: const ValueKey('admin'), user: a));
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    // Panduan pengguna baru muncul sekali
    await t.pump(const Duration(seconds: 2));
    while (find.text('Lewati').evaluate().isNotEmpty) {
      await t.tap(find.text('Lewati').last);
      await t.pump(const Duration(seconds: 1));
    }
  });
  testWidgets('detail node', (t) async {
    await login(t, 'pengelola', 'pengelola123');
    final st = (await t.runAsync(() => api.getStatus()))!;
    await open(t, NodePage(node: st.node('N2')!));
    await t.tap(find.text('24 jam'));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    await t.drag(find.byType(ListView).first, const Offset(0, -3000));
    await t.pump();
  });
  testWidgets('notifikasi 7 hari', (t) async {
    await login(t, 'pengelola', 'pengelola123');
    await open(t, const NotifikasiPage());
    await t.tap(find.text('7 hari'));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
  });
  testWidgets('SUS', (t) async {
    final u = await login(t, 'warga', 'warga123');
    await open(t, SusPage(user: u));
    await t.scrollUntilVisible(find.text('Kirim jawaban'), 400, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Kirim jawaban'));
    await t.pump(const Duration(seconds: 5));
    expect(find.text('Terima kasih'), findsNothing); // belum lengkap, tidak terkirim
  });
}
