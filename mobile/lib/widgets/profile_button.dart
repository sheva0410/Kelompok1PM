import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../pages/profil_page.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Lingkaran inisial di pojok kanan atas, membuka Profil (sama dengan tautan nama di navbar web).
class ProfileButton extends StatelessWidget {
  const ProfileButton({super.key, this.onDeck = false});

  /// `true` bila tombol berada di atas pita gelap (Deck), bukan di AppBar.
  final bool onDeck;

  @override
  Widget build(BuildContext context) {
    final user = appState.user;
    if (user == null) return const SizedBox.shrink();
    final pal = context.pal;
    return Padding(
      padding: EdgeInsets.only(right: onDeck ? 0 : 8),
      child: IconButton(
        tooltip: 'Profil dan pengaturan',
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfilPage())),
        icon: CircleAvatar(
          radius: 17,
          backgroundColor: pal.accent,
          child: Text(user.username[0].toUpperCase(), style: AppFonts.display(size: 17, color: pal.accentOn)),
        ),
      ),
    );
  }
}
