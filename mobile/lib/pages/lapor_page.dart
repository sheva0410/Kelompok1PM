import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/api.dart';
import '../data/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/level.dart';
import '../widgets/profile_button.dart';
import '../widgets/report_tile.dart';
import '../widgets/states.dart';

const _feltDesc = ['Tercium, tapi tidak mengganggu', 'Mengganggu jika lama di dekat TPS', 'Membuat mual atau sesak'];

/// Laporkan bau (warga), mengikuti web/frontend/lapor.html: formulir laporan
/// dan daftar "Laporan saya". Dipakai sebagai tab menu utama, atau dibuka dari
/// detail node dengan [initialNode] terisi.
class LaporPage extends StatefulWidget {
  const LaporPage({super.key, this.initialNode});

  /// Titik yang langsung terpilih (dari tombol Laporkan bau di detail node).
  final String? initialNode;

  @override
  State<LaporPage> createState() => _LaporPageState();
}

class _LaporPageState extends State<LaporPage> {
  final _text = TextEditingController();
  int? _felt;
  late String? _node = widget.initialNode;
  XFile? _photo;
  List<NodeInfo> _nodes = const [];
  bool _busy = false;
  Object? _error;

  /// Laporan yang baru terkirim; formulir diganti kotak "Laporan terkirim".
  Report? _sent;
  int _formGen = 0;
  List<Report>? _mine;
  Object? _mineError;

  @override
  void initState() {
    super.initState();
    _loadNodes();
    _loadMine();
    reportsVersion.addListener(_loadMine);
    nodesVersion.addListener(_loadNodes);
  }

  @override
  void dispose() {
    reportsVersion.removeListener(_loadMine);
    nodesVersion.removeListener(_loadNodes);
    _text.dispose();
    super.dispose();
  }

  // Daftar node untuk pilihan "di dekat titik mana". Bila gagal, pilihan tetap "Tidak tahu".
  Future<void> _loadNodes() async {
    try {
      final n = await api.getNodes();
      if (mounted) setState(() => _nodes = n);
    } catch (_) {}
  }

  Future<void> _loadMine() async {
    try {
      final r = await api.getReports();
      if (mounted) {
        setState(() {
          _mine = r;
          _mineError = null;
        });
      }
    } catch (e) {
      if (handleAuthError(e) || !mounted) return;
      setState(() => _mineError = e);
    }
  }

  void _again() => setState(() {
    _formGen++;
    _sent = null;
    _felt = null;
    _node = null;
    _photo = null;
    _text.clear();
  });

  Future<void> _pick(ImageSource source) async {
    try {
      final f = await ImagePicker().pickImage(source: source, maxWidth: 1280, imageQuality: 75);
      if (f != null && mounted) setState(() => _photo = f);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Foto tidak bisa diambil. Periksa izin kamera atau galeri.')));
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final rep = await api.createReport(felt: _felt ?? -1, node: _node, text: _text.text, photo: _photo?.path);
      reportsVersion.value++;
      if (!mounted) return;
      setState(() => _sent = rep);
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
    final feltErr = fieldError(_error, 'felt');
    final textErr = fieldError(_error, 'text');
    final general = _error != null && feltErr == null && textErr == null;

    final pushed = Navigator.of(context).canPop();
    return Scaffold(
      appBar: AppBar(title: const Text('Laporkan bau'), actions: pushed ? null : const [ProfileButton()]),
      body: RefreshIndicator(
        onRefresh: _loadMine,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Text('Laporan Anda dikirim ke pengelola TPS Terminal Rajabasa.', style: TextStyle(color: pal.ink2)),
            const SizedBox(height: 16),
            if (_sent != null)
              _DoneBox(report: _sent!, onAgain: _again, onClose: pushed ? () => Navigator.pop(context, true) : null)
            else ...[
              Text(
                'Seberapa bau yang Anda rasakan?',
                style: AppFonts.display(size: 20, color: pal.ink, weight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < 3; i++) ...[_FeltChoice(level: i, selected: _felt == i, onTap: () => setState(() => _felt = i)), const SizedBox(height: 8)],
              if (feltErr != null) Text(feltErr, style: TextStyle(color: pal.danger)),
              const SizedBox(height: 14),
              DropdownButtonFormField<String?>(
                key: ValueKey('node-$_formGen'),
                initialValue: _node,
                decoration: const InputDecoration(labelText: 'Di dekat titik mana?'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('Tidak tahu')),
                  for (final n in _nodes)
                    DropdownMenuItem(
                      value: n.id,
                      child: Text('${n.id} · ${n.nama}', overflow: TextOverflow.ellipsis),
                    ),
                  // Titik dari detail node tetap bisa dipilih walau daftar node belum termuat
                  if (_node != null && !_nodes.any((n) => n.id == _node)) DropdownMenuItem(value: _node, child: Text(_node!)),
                ],
                isExpanded: true,
                onChanged: (v) => setState(() => _node = v),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _text,
                minLines: 4,
                maxLines: 8,
                maxLength: 500,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: 'Ceritakan singkat',
                  hintText: 'Dari mana bau tercium, sejak kapan, dan apa yang terlihat.',
                  alignLabelWithHint: true,
                  errorText: textErr,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Foto (opsional)',
                style: TextStyle(color: pal.ink2, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              if (_photo != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.file(File(_photo!.path), height: 180, width: double.infinity, fit: BoxFit.cover),
                ),
                TextButton.icon(onPressed: () => setState(() => _photo = null), icon: const Icon(Icons.delete_outline), label: const Text('Hapus foto')),
              ] else
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pick(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: const Text('Kamera'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pick(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Galeri'),
                      ),
                    ),
                  ],
                ),
              if (general) ...[
                const SizedBox(height: 12),
                Text(
                  errorText(_error!),
                  style: TextStyle(color: pal.danger, fontWeight: FontWeight.w500),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.4)) : const Text('Kirim laporan'),
              ),
            ],
            const SizedBox(height: 28),
            Text(
              'Laporan saya',
              style: AppFonts.display(size: 21, color: pal.ink, weight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            Card(
              clipBehavior: Clip.antiAlias,
              child: _mineError != null
                  ? Padding(
                      padding: const EdgeInsets.all(12),
                      child: ErrorBox(message: errorText(_mineError!), onRetry: _loadMine),
                    )
                  : _mine == null
                  ? const Padding(padding: EdgeInsets.all(16), child: Skeleton(height: 120))
                  : _mine!.isEmpty
                  ? const EmptyNote('Anda belum pernah mengirim laporan.')
                  : Column(children: [for (final r in _mine!) ReportTile(report: r, showDate: true)]),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kotak "Laporan terkirim" pengganti formulir.
class _DoneBox extends StatelessWidget {
  const _DoneBox({required this.report, required this.onAgain, this.onClose});
  final Report report;
  final VoidCallback onAgain;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Laporan #0${report.id}',
              style: AppFonts.mono(size: 12.5, color: pal.accent, weight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              'Laporan terkirim',
              style: AppFonts.display(size: 24, color: pal.ink, weight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              'Pengelola TPS akan meninjau laporan Anda. Status sekarang: Baru. Perubahan status terlihat di daftar "Laporan saya".',
              style: TextStyle(color: pal.ink2, height: 1.45),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                FilledButton(onPressed: onAgain, child: const Text('Kirim laporan lain')),
                if (onClose != null) OutlinedButton(onPressed: onClose, child: const Text('Kembali')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Kartu pilihan tingkat bau (.choice di web).
class _FeltChoice extends StatelessWidget {
  const _FeltChoice({required this.level, required this.selected, required this.onTap});
  final int level;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final c = pal.level(level);
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            color: selected ? c.soft : pal.sheet,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? c.base : pal.rule, width: selected ? 2 : 1),
            boxShadow: selected ? [BoxShadow(color: c.glow, blurRadius: 18, offset: const Offset(0, 6))] : null,
          ),
          child: Row(
            children: [
              LevelDot(colors: c, size: 14),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      feltNames[level],
                      style: TextStyle(fontWeight: FontWeight.w600, color: pal.ink, fontSize: 15),
                    ),
                    const SizedBox(height: 2),
                    Text(_feltDesc[level], style: TextStyle(color: pal.ink2, fontSize: 13)),
                  ],
                ),
              ),
              if (selected) Icon(Icons.check_circle, color: c.base),
            ],
          ),
        ),
      ),
    );
  }
}
