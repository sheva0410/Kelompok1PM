import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/deck.dart';
import '../widgets/tour.dart';
import 'akun_pages.dart';

/// Profil dan pengaturan, mengikuti web/frontend/profil.html:
/// ganti password, email, tampilan (tema), panduan, keluar.
class ProfilPage extends StatelessWidget {
  const ProfilPage({super.key});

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

  Future<void> _replayTour(BuildContext context) async {
    final u = appState.user;
    if (u == null) return;
    await resetTour(u);
    if (!context.mounted) return;
    // Kembali ke menu utama; Beranda menampilkan panduan.
    Navigator.of(context).popUntil((r) => r.isFirst);
    tourRequest.value++;
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: ListenableBuilder(
        listenable: appState,
        builder: (context, _) {
          final user = appState.user;
          if (user == null) return const SizedBox.shrink();
          return ListView(padding: EdgeInsets.zero, children: [
            Deck(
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
                _Heading('Akun'),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(children: [
                    ListTile(
                      leading: const Icon(Icons.lock_outline),
                      title: const Text('Ganti password'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GantiPasswordPage())),
                    ),
                    Divider(height: 1, color: pal.rule2),
                    ListTile(
                      leading: const Icon(Icons.mail_outline),
                      title: const Text('Email'),
                      subtitle: Text(user.email),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => UbahEmailPage(current: user.email))),
                    ),
                  ]),
                ),
                const SizedBox(height: 24),
                _Heading('Tampilan'),
                SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(value: ThemeMode.system, label: Text('Perangkat')),
                    ButtonSegment(value: ThemeMode.light, label: Text('Terang')),
                    ButtonSegment(value: ThemeMode.dark, label: Text('Gelap')),
                  ],
                  selected: {appState.themeMode},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => appState.setTheme(s.first),
                ),
                const SizedBox(height: 24),
                _Heading('Panduan'),
                Text(
                  'Panduan singkat muncul sekali saat pertama kali masuk. Putar ulang jika ingin melihat penjelasan bagian-bagian Beranda lagi.',
                  style: TextStyle(color: pal.ink2, height: 1.45),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(onPressed: () => _replayTour(context), icon: const Icon(Icons.help_outline), label: const Text('Tampilkan panduan lagi')),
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
        },
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text, style: AppFonts.display(size: 20, color: context.pal.ink, weight: FontWeight.w600)),
      );
}
