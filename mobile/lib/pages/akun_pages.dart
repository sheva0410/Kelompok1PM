import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/api.dart';
import '../theme/app_colors.dart';

/// Ganti password, mengikuti bagian "Ganti password" di web/frontend/profil.html.
class GantiPasswordPage extends StatefulWidget {
  const GantiPasswordPage({super.key});

  @override
  State<GantiPasswordPage> createState() => _GantiPasswordPageState();
}

class _GantiPasswordPageState extends State<GantiPasswordPage> {
  final _old = TextEditingController();
  final _new = TextEditingController();
  final _new2 = TextEditingController();
  bool _show = false;
  bool _busy = false;
  Object? _error;
  String? _repeatError;

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    _new2.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _repeatError = _new2.text == _new.text ? null : 'Ulangan password baru tidak sama.';
    });
    if (_repeatError != null) return;
    setState(() => _busy = true);
    try {
      await api.changePassword(_old.text, _new.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password diganti. Pakai password baru saat masuk berikutnya.')));
      Navigator.pop(context);
    } catch (e) {
      if (handleAuthError(e) || !mounted) return;
      setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final general = _error != null && fieldError(_error, 'old') == null && fieldError(_error, 'new') == null;
    return Scaffold(
      appBar: AppBar(title: const Text('Ganti password')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 24, 20, 32), children: [
        TextField(
          controller: _old,
          obscureText: !_show,
          autofillHints: const [AutofillHints.password],
          decoration: InputDecoration(labelText: 'Password lama', errorText: fieldError(_error, 'old')),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _new,
          obscureText: !_show,
          autofillHints: const [AutofillHints.newPassword],
          decoration: InputDecoration(
            labelText: 'Password baru',
            helperText: 'Minimal 8 karakter dan berbeda dari password lama.',
            errorText: fieldError(_error, 'new'),
            errorMaxLines: 2,
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _new2,
          obscureText: !_show,
          decoration: InputDecoration(labelText: 'Ulangi password baru', errorText: _repeatError),
          onSubmitted: (_) => _submit(),
        ),
        CheckboxListTile(
          value: _show,
          onChanged: (v) => setState(() => _show = v ?? false),
          title: const Text('Tampilkan password'),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
        ),
        if (general) Text(errorText(_error!), style: TextStyle(color: pal.danger)),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.4)) : const Text('Simpan password baru'),
        ),
      ]),
    );
  }
}

/// Ubah email akun.
class UbahEmailPage extends StatefulWidget {
  const UbahEmailPage({super.key, required this.current});
  final String current;

  @override
  State<UbahEmailPage> createState() => _UbahEmailPageState();
}

class _UbahEmailPageState extends State<UbahEmailPage> {
  late final _mail = TextEditingController(text: widget.current);
  bool _busy = false;
  Object? _error;

  @override
  void dispose() {
    _mail.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await appState.updateEmail(_mail.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Email disimpan.')));
      Navigator.pop(context);
    } catch (e) {
      if (handleAuthError(e) || !mounted) return;
      setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final general = _error != null && fieldError(_error, 'email') == null;
    return Scaffold(
      appBar: AppBar(title: const Text('Ubah email')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 24, 20, 32), children: [
        TextField(
          controller: _mail,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: InputDecoration(labelText: 'Alamat email', errorText: fieldError(_error, 'email')),
          onSubmitted: (_) => _submit(),
        ),
        if (general) ...[
          const SizedBox(height: 10),
          Text(errorText(_error!), style: TextStyle(color: pal.danger)),
        ],
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.4)) : const Text('Simpan email'),
        ),
      ]),
    );
  }
}
