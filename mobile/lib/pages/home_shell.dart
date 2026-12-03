import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import 'dashboard_page.dart';
import 'laporan_page.dart';
import 'notifikasi_page.dart';
import 'profil_page.dart';

/// Menu utama setelah masuk: empat tab di bagian bawah layar.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.user});
  final User user;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  void _go(int i) => setState(() => _tab = i);

  @override
  Widget build(BuildContext context) {
    final warga = widget.user.role == Role.warga;
    return Scaffold(
      // IndexedStack menyimpan isi tiap tab, jadi posisi gulir tidak hilang saat pindah tab.
      body: IndexedStack(index: _tab, children: [
        DashboardPage(user: widget.user, openReports: () => _go(1)),
        LaporanPage(user: widget.user),
        const NotifikasiPage(),
        ProfilPage(user: widget.user),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _go,
        destinations: [
          const NavigationDestination(icon: Icon(Icons.space_dashboard_outlined), selectedIcon: Icon(Icons.space_dashboard), label: 'Beranda'),
          NavigationDestination(icon: const Icon(Icons.forum_outlined), selectedIcon: const Icon(Icons.forum), label: warga ? 'Laporan saya' : 'Laporan'),
          const NavigationDestination(icon: Icon(Icons.notifications_outlined), selectedIcon: Icon(Icons.notifications), label: 'Notifikasi'),
          const NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profil'),
        ],
      ),
    );
  }
}
