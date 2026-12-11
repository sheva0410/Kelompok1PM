import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/api.dart';
import '../data/models.dart';
import '../theme/app_colors.dart';
import 'admin_page.dart';
import 'dashboard_page.dart';
import 'lapor_page.dart';
import 'laporan_page.dart';
import 'notifikasi_page.dart';
import 'sus_page.dart';

/// Menu utama setelah masuk. Isinya sama dengan navbar web per peran:
/// - Warga: Beranda, Laporkan bau, Kuesioner
/// - Pengelola: Beranda, Laporan warga, Notifikasi, Kuesioner
/// - Admin: + Kelola node
/// Profil dibuka dari lingkaran inisial di pojok kanan atas, seperti di web.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.user});
  final User user;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

enum _Tab { beranda, lapor, laporan, notifikasi, kelola, kuesioner }

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  int _baru = 0;
  Timer? _timer;

  Role get _role => widget.user.role;

  List<_Tab> get _tabs => switch (_role) {
        Role.warga => const [_Tab.beranda, _Tab.lapor, _Tab.kuesioner],
        Role.pengelola => const [_Tab.beranda, _Tab.laporan, _Tab.notifikasi, _Tab.kuesioner],
        Role.admin => const [_Tab.beranda, _Tab.laporan, _Tab.notifikasi, _Tab.kelola, _Tab.kuesioner],
      };

  @override
  void initState() {
    super.initState();
    if (_role != Role.warga) {
      _refreshBadge();
      _timer = Timer.periodic(const Duration(seconds: 60), (_) => _refreshBadge());
      reportsVersion.addListener(_refreshBadge);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    reportsVersion.removeListener(_refreshBadge);
    super.dispose();
  }

  // Jumlah laporan baru di menu Laporan (badge di navbar web). Tidak wajib: abaikan bila gagal.
  Future<void> _refreshBadge() async {
    try {
      final list = await api.getReports();
      if (mounted) setState(() => _baru = list.where((r) => r.status == ReportStatus.baru).length);
    } catch (_) {}
  }

  void _go(_Tab t) {
    final i = _tabs.indexOf(t);
    if (i >= 0) setState(() => _index = i);
  }

  Widget _page(_Tab t) => switch (t) {
        _Tab.beranda => DashboardPage(
            user: widget.user,
            openReports: () => _go(_role == Role.warga ? _Tab.lapor : _Tab.laporan),
            openNotifs: () => _go(_Tab.notifikasi),
          ),
        _Tab.lapor => const LaporPage(),
        _Tab.laporan => const LaporanPage(),
        _Tab.notifikasi => const NotifikasiPage(),
        _Tab.kelola => const AdminPage(),
        _Tab.kuesioner => SusPage(user: widget.user),
      };

  NavigationDestination _dest(_Tab t) => switch (t) {
        _Tab.beranda => const NavigationDestination(icon: Icon(Icons.space_dashboard_outlined), selectedIcon: Icon(Icons.space_dashboard), label: 'Beranda'),
        _Tab.lapor => const NavigationDestination(icon: Icon(Icons.campaign_outlined), selectedIcon: Icon(Icons.campaign), label: 'Laporkan bau'),
        _Tab.laporan => NavigationDestination(
            icon: Badge(isLabelVisible: _baru > 0, label: Text('$_baru'), child: const Icon(Icons.forum_outlined)),
            selectedIcon: Badge(isLabelVisible: _baru > 0, label: Text('$_baru'), child: const Icon(Icons.forum)),
            label: 'Laporan',
            tooltip: _baru > 0 ? 'Laporan warga, $_baru baru' : 'Laporan warga',
          ),
        _Tab.notifikasi => const NavigationDestination(icon: Icon(Icons.notifications_outlined), selectedIcon: Icon(Icons.notifications), label: 'Notifikasi'),
        _Tab.kelola => const NavigationDestination(icon: Icon(Icons.settings_input_antenna_outlined), selectedIcon: Icon(Icons.settings_input_antenna), label: 'Kelola node'),
        _Tab.kuesioner => const NavigationDestination(icon: Icon(Icons.fact_check_outlined), selectedIcon: Icon(Icons.fact_check), label: 'Kuesioner'),
      };

  @override
  Widget build(BuildContext context) {
    final tabs = _tabs;
    return Scaffold(
      body: Column(children: [
        const _SimErrorBanner(),
        Expanded(
          // IndexedStack menyimpan isi tiap tab, jadi posisi gulir tidak hilang saat pindah tab.
          child: IndexedStack(index: _index, children: [for (final t in tabs) _page(t)]),
        ),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        labelBehavior: tabs.length > 4 ? NavigationDestinationLabelBehavior.onlyShowSelected : null,
        destinations: [for (final t in tabs) _dest(t)],
      ),
    );
  }
}

/// Pita "Simulasi gangguan server aktif" (banners() di web).
class _SimErrorBanner extends StatelessWidget {
  const _SimErrorBanner();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: simErrorOn,
        builder: (context, on, _) {
          if (!on) return const SizedBox.shrink();
          final pal = context.pal;
          return Material(
            color: pal.lv2.base,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
                child: Row(children: [
                  Expanded(
                    child: Text('Simulasi gangguan server aktif. Semua permintaan data akan gagal.', style: TextStyle(color: pal.lv2.on, fontSize: 13, fontWeight: FontWeight.w500)),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: pal.lv2.on),
                    onPressed: () {
                      if (api is MockControls) (api as MockControls).simError = false;
                      simErrorOn.value = false;
                      nodesVersion.value++;
                    },
                    child: const Text('Matikan'),
                  ),
                ]),
              ),
            ),
          );
        },
      );
}
