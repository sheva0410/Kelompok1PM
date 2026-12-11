import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/api.dart';
import '../data/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import '../widgets/denah.dart';
import '../widgets/level.dart';
import '../widgets/profile_button.dart';
import '../widgets/states.dart';

/// Kelola node (admin), mengikuti web/frontend/admin.html: posisi node pada denah,
/// daftarkan node baru, data contoh, node dan R0, akun.
class AdminPage extends StatefulWidget {
  const AdminPage({super.key});

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  List<NodeInfo>? _nodes;
  TpsStatus? _status;
  Object? _error;
  List<User>? _accounts;
  Object? _accError;

  /// Mode ubah posisi: salinan posisi sebelum digeser, untuk tombol Batal.
  Map<String, ({double x, double y})>? _backup;
  bool _savingPos = false;

  @override
  void initState() {
    super.initState();
    _load();
    _loadAccounts();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final res = await Future.wait([api.getNodes(), api.getStatus()]);
      if (!mounted) return;
      setState(() {
        _nodes = res[0] as List<NodeInfo>;
        _status = res[1] as TpsStatus;
        _backup = null;
      });
    } catch (e) {
      if (handleAuthError(e) || !mounted) return;
      setState(() => _error = e);
    }
  }

  Future<void> _loadAccounts() async {
    setState(() => _accError = null);
    try {
      final a = await api.getAccounts();
      if (mounted) setState(() => _accounts = a);
    } catch (e) {
      if (handleAuthError(e) || !mounted) return;
      setState(() => _accError = e);
    }
  }

  /// Data berubah: muat ulang halaman ini dan beri tahu halaman lain.
  void _changed() {
    nodesVersion.value++;
    _load();
  }

  void _toast(String msg) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  void _fail(Object e) {
    if (!handleAuthError(e) && mounted) _toast('Gagal: ${errorText(e)}');
  }

  Future<bool> _confirm(String title, String body, String ok, {bool danger = true}) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
            FilledButton(
              style: danger ? FilledButton.styleFrom(backgroundColor: c.pal.danger) : null,
              onPressed: () => Navigator.pop(c, true),
              child: Text(ok),
            ),
          ],
        ),
      ) ??
      false;

  /* ---------- denah ---------- */

  List<NodeStatus> _merged() {
    final st = _status!;
    return [
      for (final n in _nodes!)
        (st.node(n.id) ??
                NodeStatus(id: n.id, nama: n.nama, x: n.x, y: n.y, active: false, noData: true, level: null, lastT: null, trend: Trend.stabil, suhu: null, rh: null))
            .copyWith(x: n.x, y: n.y, nama: n.nama),
    ];
  }

  void _move(String id, double x, double y) => setState(() {
        _nodes = [for (final n in _nodes!) n.id == id ? n.copyWith(x: x, y: y) : n];
      });

  Future<void> _savePositions() async {
    setState(() => _savingPos = true);
    try {
      await api.saveNodePositions([for (final n in _nodes!) (id: n.id, x: n.x, y: n.y)]);
      _toast('Posisi node disimpan.');
      _changed();
    } catch (e) {
      if (!handleAuthError(e) && mounted) _toast('Posisi belum tersimpan: ${errorText(e)}');
    } finally {
      if (mounted) setState(() => _savingPos = false);
    }
  }

  void _cancelPositions() => setState(() {
        final b = _backup!;
        _nodes = [for (final n in _nodes!) n.copyWith(x: b[n.id]!.x, y: b[n.id]!.y)];
        _backup = null;
      });

  /* ---------- node ---------- */

  Future<void> _editR0(NodeInfo n) async {
    final input = TextEditingController(text: n.r0?.join(', ') ?? '');
    final text = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(n.r0 == null ? 'Catat R0 ${n.id}' : 'Ubah R0 ${n.id}'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Salin sembilan nilai R0 (kΩ) dari Serial Monitor ESP32 ${n.id}, urutan MQ-2 sampai MQ-136, dipisah koma.'),
            const SizedBox(height: 12),
            TextField(
              controller: input,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Nilai R0', hintText: '9.8, 61.2, 20.4, ...'),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(c, input.text), child: const Text('Simpan R0')),
        ],
      ),
    );
    if (text == null || !mounted) return;
    // Desimal ditulis dengan titik, seperti keluaran Serial Monitor; koma memisahkan nilai.
    final values = text.split(RegExp(r'[,;\s]+')).where((v) => v.isNotEmpty).map((v) => double.tryParse(v) ?? 0).toList();
    if (values.length != sensors.length || values.any((v) => v <= 0)) {
      _toast('Isi ${sensors.length} angka R0 yang lebih dari 0, dipisah koma.');
      return;
    }
    try {
      await api.saveR0(n.id, values);
      _toast('R0 ${n.id} dicatat.');
      _changed();
    } catch (e) {
      _fail(e);
    }
  }

  Future<void> _deleteNode(NodeInfo n) async {
    final ok = await _confirm('Hapus ${n.id}?', 'Posisi, nilai R0, dan histori node ini ikut terhapus dan tidak bisa dikembalikan.', 'Hapus node');
    if (!ok) return;
    try {
      await api.deleteNode(n.id);
      _toast('Node ${n.id} dihapus.');
      _changed();
    } catch (e) {
      _fail(e);
    }
  }

  Future<void> _editNode(NodeInfo n) async {
    final saved = await showDialog<bool>(context: context, builder: (_) => _EditLocationDialog(node: n));
    if (saved == true) {
      _toast('Lokasi ${n.id} diperbarui.');
      _changed();
    }
  }

  /* ---------- akun ---------- */

  Future<void> _deleteAccount(User a) async {
    final ok = await _confirm('Hapus akun ${a.username}?', 'Pemilik akun tidak bisa masuk lagi.', 'Hapus akun');
    if (!ok) return;
    try {
      await api.deleteAccount(a.username);
      _toast('Akun ${a.username} dihapus.');
      _loadAccounts();
    } catch (e) {
      _fail(e);
    }
  }

  Future<void> _addAccount() async {
    final saved = await showDialog<bool>(context: context, builder: (_) => const _AddAccountDialog());
    if (saved == true) {
      _toast('Akun baru disimpan.');
      _loadAccounts();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final editing = _backup != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Kelola node'), actions: const [ProfileButton()]),
      body: RefreshIndicator(
        onRefresh: () async {
          await Future.wait([_load(), _loadAccounts()]);
        },
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
          Text('Daftarkan node, atur posisinya di denah, catat nilai udara bersih (R0), dan kelola akun.', style: TextStyle(color: pal.ink2, height: 1.45)),

          // Posisi node pada denah
          _Section(
            title: 'Posisi node pada denah',
            trailing: _nodes == null
                ? null
                : editing
                    ? Wrap(spacing: 6, children: [
                        TextButton(onPressed: _savingPos ? null : _cancelPositions, child: const Text('Batal')),
                        FilledButton(onPressed: _savingPos ? null : _savePositions, child: const Text('Simpan posisi')),
                      ])
                    : OutlinedButton(
                        onPressed: () => setState(() => _backup = {for (final n in _nodes!) n.id: (x: n.x, y: n.y)}),
                        child: const Text('Ubah posisi'),
                      ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (_error != null)
                ErrorBox(message: errorText(_error!), onRetry: _load)
              else if (_nodes == null || _status == null)
                const Skeleton(height: 220)
              else
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Denah(nodes: _merged(), onMove: editing ? _move : null),
                ),
              const SizedBox(height: 8),
              Text(
                editing
                    ? 'Geser penanda node ke posisi pemasangan. Koordinat dalam meter dari pojok barat laut pagar.'
                    : 'Posisi disimpan sebagai pos_x dan pos_y (meter) dan dipakai di denah web dan aplikasi.',
                style: TextStyle(color: pal.ink3, fontSize: 12.5, height: 1.4),
              ),
            ]),
          ),

          // Daftarkan node baru
          _Section(
            title: 'Daftarkan node baru',
            child: _nodes == null ? const Skeleton(height: 200) : _NodeForm(nodes: _nodes!, onAdded: _changed),
          ),

          // Data contoh
          if (api is MockControls) _Section(title: 'Data contoh', sub: 'khusus mockup', child: _MockPanel(onChanged: _changed)),

          // Node dan R0
          _Section(
            title: 'Node dan nilai udara bersih (R0)',
            sub: 'kΩ · diukur setelah pemanasan 24–48 jam',
            child: _nodes == null || _status == null
                ? (_error != null ? Text('Daftar node belum bisa dimuat.', style: TextStyle(color: pal.ink3)) : const Skeleton(height: 200))
                : Column(children: [
                    for (final n in _nodes!)
                      _NodeCard(
                        node: n,
                        status: _status!.node(n.id),
                        onR0: () => _editR0(n),
                        onEdit: () => _editNode(n),
                        onDelete: () => _deleteNode(n),
                      ),
                  ]),
          ),

          // Akun
          _Section(
            title: 'Akun',
            trailing: OutlinedButton.icon(onPressed: _addAccount, icon: const Icon(Icons.person_add_alt, size: 18), label: const Text('Tambah akun')),
            child: _accError != null
                ? ErrorBox(message: errorText(_accError!), onRetry: _loadAccounts)
                : _accounts == null
                    ? const Skeleton(height: 160)
                    : Card(
                        clipBehavior: Clip.antiAlias,
                        child: Column(children: [
                          for (final a in _accounts!)
                            ListTile(
                              title: Text.rich(TextSpan(children: [
                                TextSpan(text: a.username, style: AppFonts.mono(size: 14, color: pal.ink, weight: FontWeight.w600)),
                                if (a.username == appState.user?.username) TextSpan(text: '  (Anda)', style: TextStyle(color: pal.ink3, fontSize: 13)),
                              ])),
                              subtitle: Text('${a.role.label} · ${a.email}'),
                              trailing: a.username == appState.user?.username
                                  ? null
                                  : IconButton(
                                      tooltip: 'Hapus akun ${a.username}',
                                      onPressed: () => _deleteAccount(a),
                                      icon: Icon(Icons.delete_outline, color: pal.danger),
                                    ),
                            ),
                        ]),
                      ),
          ),
        ]),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.sub, this.trailing});
  final String title;
  final String? sub;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 6, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(title, style: AppFonts.display(size: 20, color: pal.ink, weight: FontWeight.w600)),
            if (sub != null) Text(sub!, style: TextStyle(color: pal.ink3, fontSize: 12.5)),
          ]),
          ?trailing,
        ]),
        const SizedBox(height: 10),
        child,
      ]),
    );
  }
}

/* ---------- daftarkan node baru ---------- */

class _NodeForm extends StatefulWidget {
  const _NodeForm({required this.nodes, required this.onAdded});
  final List<NodeInfo> nodes;
  final VoidCallback onAdded;

  @override
  State<_NodeForm> createState() => _NodeFormState();
}

class _NodeFormState extends State<_NodeForm> {
  final _id = TextEditingController();
  final _nama = TextEditingController();
  final _x = TextEditingController(text: '13');
  final _y = TextEditingController(text: '7,5');
  bool _busy = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _suggestId();
  }

  @override
  void didUpdateWidget(_NodeForm old) {
    super.didUpdateWidget(old);
    if (_id.text.isEmpty) _suggestId();
  }

  // Usulkan ID berikutnya: N + (angka terbesar + 1)
  void _suggestId() {
    final max = widget.nodes.fold(0, (m, n) {
      final k = int.tryParse(n.id.substring(1));
      return k != null && k > m ? k : m;
    });
    _id.text = 'N${max + 1}';
  }

  @override
  void dispose() {
    _id.dispose();
    _nama.dispose();
    _x.dispose();
    _y.dispose();
    super.dispose();
  }

  double _num(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.')) ?? double.nan;

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      final id = _id.text.trim().toUpperCase();
      await api.addNode(id: id, nama: _nama.text, x: _num(_x), y: _num(_y));
      _id.clear();
      _nama.clear();
      _x.text = '13';
      _y.text = '7,5';
      messenger.showSnackBar(SnackBar(content: Text('Node $id terdaftar. Catat R0 dari Serial Monitor setelah perangkat dikalibrasi.')));
      widget.onAdded();
    } catch (e) {
      if (handleAuthError(e) || !mounted) return;
      if (e is ApiException && e.fields.isNotEmpty) {
        setState(() => _error = e);
      } else {
        messenger.showSnackBar(SnackBar(content: Text('Gagal mendaftarkan node: ${errorText(e)}')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    const num = TextInputType.numberWithOptions(decimal: true);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(controller: _id, textCapitalization: TextCapitalization.characters, decoration: InputDecoration(labelText: 'ID node', errorText: fieldError(_error, 'id'), errorMaxLines: 2)),
          const SizedBox(height: 12),
          TextField(
            controller: _nama,
            decoration: InputDecoration(labelText: 'Lokasi', hintText: 'Contoh: Sisi utara, dekat pintu samping', errorText: fieldError(_error, 'nama')),
          ),
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: TextField(controller: _x, keyboardType: num, decoration: InputDecoration(labelText: 'Posisi x (m)', errorText: fieldError(_error, 'x'), errorMaxLines: 2))),
            const SizedBox(width: 12),
            Expanded(child: TextField(controller: _y, keyboardType: num, decoration: InputDecoration(labelText: 'Posisi y (m)', errorText: fieldError(_error, 'y'), errorMaxLines: 2))),
          ]),
          const SizedBox(height: 10),
          Text(
            'x dari 0 sampai 26 m (barat ke timur), y dari 0 sampai 15 m (utara ke selatan). Posisi bisa digeser lagi di denah. '
            'Node baru tampil sebagai "Belum ada data" sampai perangkatnya mengirim data.',
            style: TextStyle(color: pal.ink3, fontSize: 12.5, height: 1.4),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.4)) : const Text('Daftarkan node'),
          ),
        ]),
      ),
    );
  }
}

/* ---------- data contoh ---------- */

class _MockPanel extends StatefulWidget {
  const _MockPanel({required this.onChanged});
  final VoidCallback onChanged;

  @override
  State<_MockPanel> createState() => _MockPanelState();
}

class _MockPanelState extends State<_MockPanel> {
  MockControls get _m => api as MockControls;
  late int _scen = _m.scenario;

  Future<void> _apply() async {
    await _m.setScenario(_scen);
    reportsVersion.value++;
    widget.onChanged();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Skenario "${_m.scenarios[_scen]}" diterapkan.')));
  }

  Future<void> _reset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Reset semua data contoh?'),
        content: const Text('Semua akun baru, node baru, laporan, dan perubahan akan hilang, dan Anda akan keluar.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: c.pal.danger), onPressed: () => Navigator.pop(c, true), child: const Text('Reset')),
        ],
      ),
    );
    if (ok != true) return;
    await _m.reset();
    await appState.logout();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DropdownButtonFormField<int>(
            initialValue: _scen,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Skenario data sensor'),
            items: [for (var i = 0; i < _m.scenarios.length; i++) DropdownMenuItem(value: i, child: Text(_m.scenarios[i]))],
            onChanged: (v) => setState(() => _scen = v ?? _scen),
          ),
          const SizedBox(height: 8),
          Text('Mengganti skenario membuat ulang data sensor dan laporan contoh. Akun tetap disimpan.', style: TextStyle(color: pal.ink3, fontSize: 12.5)),
          const SizedBox(height: 12),
          Wrap(spacing: 10, runSpacing: 8, children: [
            OutlinedButton(onPressed: _apply, child: const Text('Terapkan skenario')),
            OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: pal.danger, side: BorderSide(color: pal.danger)),
              onPressed: _reset,
              child: const Text('Reset semua data contoh'),
            ),
          ]),
          const SizedBox(height: 6),
          ValueListenableBuilder<bool>(
            valueListenable: simErrorOn,
            builder: (context, on, _) => SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: on,
              title: const Text('Simulasikan server tidak merespons'),
              subtitle: const Text('Untuk menguji tampilan error dan tombol "Coba lagi". Berlaku sampai aplikasi ditutup atau dimatikan dari pita merah di atas.'),
              onChanged: (v) {
                _m.simError = v;
                simErrorOn.value = v;
                widget.onChanged();
              },
            ),
          ),
        ]),
      ),
    );
  }
}

/* ---------- node dan R0 ---------- */

class _NodeCard extends StatelessWidget {
  const _NodeCard({required this.node, required this.status, required this.onR0, required this.onEdit, required this.onDelete});
  final NodeInfo node;
  final NodeStatus? status;
  final VoidCallback onR0, onEdit, onDelete;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final n = node, s = status;
    final noData = s == null || s.noData;
    final mono = AppFonts.mono(size: 12.5, color: pal.ink2);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(n.id, style: AppFonts.mono(size: 16, color: pal.ink, weight: FontWeight.w700)),
            if (noData)
              const LevelPill(level: null, active: false, label: 'Belum ada data')
            else
              LevelPill(level: s.active ? 0 : null, active: s.active, label: s.active ? 'Aktif' : 'Tidak aktif'),
          ]),
          const SizedBox(height: 6),
          Text(n.nama, style: TextStyle(color: pal.ink)),
          const SizedBox(height: 2),
          Text('Posisi ${num1(n.x)} , ${num1(n.y)} m', style: mono),
          const SizedBox(height: 10),
          Text(n.r0At == null ? 'R0 belum dicatat' : 'R0 dicatat ${dateTime(n.r0At!)}', style: TextStyle(color: n.r0At == null ? pal.ink3 : pal.ink2, fontSize: 13)),
          if (n.r0 != null) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (var j = 0; j < sensors.length; j++)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: pal.paper2, borderRadius: BorderRadius.circular(6), border: Border.all(color: pal.rule2)),
                  child: Text('${sensors[j].name} ${num1(n.r0![j])}', style: AppFonts.mono(size: 12, color: pal.ink)),
                ),
            ]),
          ],
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 4, children: [
            OutlinedButton(onPressed: onR0, child: Text(n.r0 == null ? 'Catat R0' : 'Ubah R0')),
            TextButton(onPressed: onEdit, child: const Text('Ubah lokasi')),
            TextButton(style: TextButton.styleFrom(foregroundColor: pal.danger), onPressed: onDelete, child: const Text('Hapus')),
          ]),
        ]),
      ),
    );
  }
}

class _EditLocationDialog extends StatefulWidget {
  const _EditLocationDialog({required this.node});
  final NodeInfo node;

  @override
  State<_EditLocationDialog> createState() => _EditLocationDialogState();
}

class _EditLocationDialogState extends State<_EditLocationDialog> {
  late final _c = TextEditingController(text: widget.node.nama);
  bool _busy = false;
  Object? _error;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await api.updateNode(widget.node.id, _c.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (handleAuthError(e) || !mounted) return;
      setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Lokasi ${widget.node.id}'),
        content: TextField(
          controller: _c,
          autofocus: true,
          decoration: InputDecoration(labelText: 'Lokasi', errorText: _error == null ? null : (fieldError(_error, 'nama') ?? errorText(_error!))),
          onSubmitted: (_) => _save(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
          FilledButton(onPressed: _busy ? null : _save, child: const Text('Simpan')),
        ],
      );
}

/* ---------- tambah akun ---------- */

class _AddAccountDialog extends StatefulWidget {
  const _AddAccountDialog();

  @override
  State<_AddAccountDialog> createState() => _AddAccountDialogState();
}

class _AddAccountDialogState extends State<_AddAccountDialog> {
  final _user = TextEditingController();
  final _mail = TextEditingController();
  final _pass = TextEditingController();
  Role _role = Role.pengelola;
  bool _busy = false;
  Object? _error;

  @override
  void dispose() {
    _user.dispose();
    _mail.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await api.addAccount(username: _user.text, email: _mail.text, password: _pass.text, role: _role);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (handleAuthError(e) || !mounted) return;
      setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final general = _error != null && (_error is! ApiException || (_error as ApiException).fields.isEmpty);
    return AlertDialog(
      title: const Text('Tambah akun'),
      scrollable: true,
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: _user, decoration: InputDecoration(labelText: 'Username', errorText: fieldError(_error, 'username'), errorMaxLines: 2)),
        const SizedBox(height: 10),
        TextField(controller: _mail, keyboardType: TextInputType.emailAddress, decoration: InputDecoration(labelText: 'Email', errorText: fieldError(_error, 'email'))),
        const SizedBox(height: 10),
        TextField(controller: _pass, obscureText: true, decoration: InputDecoration(labelText: 'Password awal', errorText: fieldError(_error, 'password'))),
        const SizedBox(height: 10),
        DropdownButtonFormField<Role>(
          initialValue: _role,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Peran'),
          items: const [
            DropdownMenuItem(value: Role.pengelola, child: Text('Pengelola TPS')),
            DropdownMenuItem(value: Role.admin, child: Text('Administrator')),
          ],
          onChanged: (v) => setState(() => _role = v ?? _role),
        ),
        if (general) ...[const SizedBox(height: 10), Text(errorText(_error!), style: TextStyle(color: context.pal.danger))],
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('Simpan akun')),
      ],
    );
  }
}
