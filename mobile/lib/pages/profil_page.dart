import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/deck.dart';

/// Profil: data akun, pilihan tema, keluar.
/// Bisa dilanjutkan: ganti password dan ubah email (lihat web/frontend/profil.html).
class ProfilPage extends StatelessWidget {
  const ProfilPage({super.key, required this.user});
  final User user;

  Future<void> _logout(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Keluar dari akun?'),
        content: const Text('Anda perlu masuk lagi untuk melihat data.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Keluar')),
        ],
      ),
    );
    if (ok == true) await appState.logout();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return ListView(padding: EdgeInsets.zero, children: [
      Deck(
        padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 20, 16, 22),
        child: Row(children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: pal.accent,
            child: Text(user.username[0].toUpperCase(), style: AppFonts.display(size: 26, color: pal.accentOn)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(user.username, style: AppFonts.display(size: 26, color: Colors.white)),
              const SizedBox(height: 4),
              Text('${user.role.label} · ${user.email}', style: const TextStyle(color: AppPalette.deckInk2, fontSize: 13)),
            ]),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Tema', style: AppFonts.display(size: 20, color: pal.ink, weight: FontWeight.w600)),
          const SizedBox(height: 10),
          ListenableBuilder(
            listenable: appState,
            builder: (context, _) => SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('Perangkat')),
                ButtonSegment(value: ThemeMode.light, label: Text('Terang')),
                ButtonSegment(value: ThemeMode.dark, label: Text('Gelap')),
              ],
              selected: {appState.themeMode},
              showSelectedIcon: false,
              onSelectionChanged: (s) => appState.setTheme(s.first),
            ),
          ),
          const SizedBox(height: 28),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: pal.danger, side: BorderSide(color: pal.danger)),
            onPressed: () => _logout(context),
            icon: const Icon(Icons.logout),
            label: const Text('Keluar'),
          ),
        ]),
      ),
    ]);
  }
}
