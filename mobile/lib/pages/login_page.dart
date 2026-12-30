import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/api.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/brand.dart';
import '../widgets/deck.dart';
import 'register_page.dart';

/// Halaman masuk, mengikuti web/frontend/index.html.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _user = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;
  bool _showPass = false;
  String? _error;

  @override
  void dispose() {
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_user.text.trim().isEmpty || _pass.text.isEmpty) {
      setState(() => _error = 'Isi username dan password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await appState.login(_user.text, _pass.text);
      // Berhasil: main.dart otomatis mengganti halaman ke menu utama.
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _fill(String u, String p) {
    _user.text = u;
    _pass.text = p;
    setState(() => _error = null);
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Scaffold(
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          Deck(
            padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 18, 20, 26),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const BrandMark(),
              const SizedBox(height: 28),
              Text(
                'Bau sampah terpantau dari titik pemantau, setiap menit.',
                style: AppFonts.display(size: 30, color: Colors.white, weight: FontWeight.w600).copyWith(height: 1.1),
              ),
              const SizedBox(height: 10),
              const Text(
                'Sembilan sensor gas di tiap node membaca udara di sekitar TPS Terminal Rajabasa.',
                style: TextStyle(color: AppPalette.deckInk2, height: 1.45),
              ),
              const SizedBox(height: 22),
              const Row(children: [
                _Stat('4', 'node pemantau'),
                _Stat('9', 'sensor gas'),
                _Stat('60 dtk', 'interval baca'),
              ]),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
            child: AutofillGroup(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Masuk', style: AppFonts.display(size: 28, color: pal.ink)),
                const SizedBox(height: 18),
                TextField(
                  controller: _user,
                  decoration: const InputDecoration(labelText: 'Username'),
                  autofillHints: const [AutofillHints.username],
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _pass,
                  obscureText: !_showPass,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    suffixIcon: IconButton(
                      tooltip: _showPass ? 'Sembunyikan password' : 'Tampilkan password',
                      icon: Icon(_showPass ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                      onPressed: () => setState(() => _showPass = !_showPass),
                    ),
                  ),
                  autofillHints: const [AutofillHints.password],
                  onSubmitted: (_) => _submit(),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: TextStyle(color: pal.danger, fontWeight: FontWeight.w500)),
                ],
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.4))
                      : const Text('Masuk'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RegisterPage())),
                  child: const Text('Belum punya akun? Daftar sebagai warga'),
                ),
                // Akun contoh hanya ada pada data contoh, bukan di server.
                if (api is MockControls) ...[
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: pal.paper2,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: pal.rule2),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Akun contoh (ketuk untuk mengisi):', style: TextStyle(color: pal.ink2, fontSize: 13)),
                    const SizedBox(height: 10),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final a in const [('pengelola', 'pengelola123'), ('admin', 'admin123'), ('warga', 'warga123')])
                        OutlinedButton(onPressed: () => _fill(a.$1, a.$2), child: Text(a.$1)),
                    ]),
                  ]),
                ),
                ],
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label);
  final String value, label;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          margin: const EdgeInsets.only(right: 8),
          padding: const EdgeInsets.fromLTRB(10, 9, 8, 9),
          decoration: BoxDecoration(
            color: AppPalette.deckGlass,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppPalette.deckLine),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: AppFonts.display(size: 22, color: Colors.white)),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(color: AppPalette.deckInk2, fontSize: 11.5)),
          ]),
        ),
      );
}
