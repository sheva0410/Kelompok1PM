import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Daftar akun warga, mengikuti web/frontend/register.html.
/// Akun pengelola dan admin dibuat oleh admin lewat web.
class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _user = TextEditingController();
  final _mail = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;
  bool _showPass = false;
  Object? _error;

  @override
  void dispose() {
    _user.dispose();
    _mail.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await appState.register(username: _user.text, email: _mail.text, password: _pass.text);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final general = _error != null && fieldError(_error, 'username') == null && fieldError(_error, 'email') == null && fieldError(_error, 'password') == null;
    return Scaffold(
      appBar: AppBar(title: const Text('Daftar akun warga')),
      body: AutofillGroup(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 24, 20, 32), children: [
          Text('Buat akun', style: AppFonts.display(size: 28, color: pal.ink)),
          const SizedBox(height: 6),
          Text('Dengan akun warga Anda bisa melihat kondisi bau di TPS dan mengirim laporan.', style: TextStyle(color: pal.ink2, height: 1.45)),
          const SizedBox(height: 20),
          TextField(
            controller: _user,
            decoration: InputDecoration(labelText: 'Username', errorText: fieldError(_error, 'username'), errorMaxLines: 2),
            autofillHints: const [AutofillHints.newUsername],
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _mail,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(labelText: 'Email', errorText: fieldError(_error, 'email')),
            autofillHints: const [AutofillHints.email],
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _pass,
            obscureText: !_showPass,
            decoration: InputDecoration(
              labelText: 'Password',
              helperText: 'Minimal 8 karakter.',
              errorText: fieldError(_error, 'password'),
              suffixIcon: IconButton(
                tooltip: _showPass ? 'Sembunyikan password' : 'Tampilkan password',
                icon: Icon(_showPass ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                onPressed: () => setState(() => _showPass = !_showPass),
              ),
            ),
            autofillHints: const [AutofillHints.newPassword],
            onSubmitted: (_) => _submit(),
          ),
          if (general) ...[
            const SizedBox(height: 12),
            Text(errorText(_error!), style: TextStyle(color: pal.danger, fontWeight: FontWeight.w500)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.4)) : const Text('Daftar'),
          ),
          const SizedBox(height: 12),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Sudah punya akun? Masuk')),
        ]),
      ),
    );
  }
}
