import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/api.dart';
import '../data/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import '../widgets/level.dart';
import '../widgets/pager.dart';
import '../widgets/profile_button.dart';
import '../widgets/states.dart';
import 'node_page.dart';

/// Riwayat notifikasi untuk pengelola dan admin, mengikuti web/frontend/notifikasi.html:
/// ringkasan, saring jenis / rentang / node, 10 per halaman, kanal dan status kirim.
class NotifikasiPage extends StatefulWidget {
  const NotifikasiPage({super.key});

  @override
  State<NotifikasiPage> createState() => _NotifikasiPageState();
}

class _NotifikasiPageState extends State<NotifikasiPage> {
  static const _perPage = 10;

  List<AppNotification>? _all;
  List<NodeInfo> _nodes = const [];
  Object? _error;
  String _type = 'semua';
  int _hours = 24;
  String? _node;
  int _page = 1;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _loadNodes();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => _load(quiet: true));
    nodesVersion.addListener(_loadNodes);
  }

  @override
  void dispose() {
    _timer?.cancel();
    nodesVersion.removeListener(_loadNodes);
    super.dispose();
  }

  // Saringan node tidak wajib: abaikan bila gagal.
  Future<void> _loadNodes() async {
    try {
      final n = await api.getNodes();
      if (mounted) setState(() => _nodes = n);
    } catch (_) {}
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _all = null;
        _error = null;
      });
    }
    try {
      final r = await api.getNotifications(hours: _hours);
      if (mounted) {
        setState(() {
          _all = r;
          _error = null;
        });
      }
    } catch (e) {
      if (handleAuthError(e) || !mounted) return;
      if (quiet && _all != null) return;
      setState(() => _error = e);
    }
  }

  String get _hoursText => _hours == 24 ? '24 jam' : (_hours == 72 ? '3 hari' : '7 hari');

  Future<void> _openNode(String id) async {
    try {
      final st = await api.getStatus();
      final n = st.node(id);
      if (n != null && mounted) Navigator.of(context).push(MaterialPageRoute(builder: (_) => NodePage(node: n)));
    } catch (e) {
      if (!handleAuthError(e) && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final all = _all;
    final list = all?.where((n) => (_type == 'semua' || n.jenis == _type) && (_node == null || n.node == _node)).toList();
    final pages = list == null ? 1 : (list.length / _perPage).ceil().clamp(1, 1 << 20);
    final page = _page.clamp(1, pages);
    final view = list?.skip((page - 1) * _perPage).take(_perPage).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Riwayat notifikasi'),
        actions: [
          IconButton(tooltip: 'Muat ulang', onPressed: () => _load(), icon: const Icon(Icons.refresh)),
          const ProfileButton(),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(quiet: true),
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
          Text(
            'Peringatan yang dikirim otomatis lewat n8n saat node berstatus Tinggi 3 kali berturut-turut atau berhenti mengirim data.',
            style: TextStyle(color: pal.ink2, height: 1.45),
          ),
          const SizedBox(height: 14),
          if (all != null)
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.6,
              children: [
                _Stat(all.length, 'notifikasi terkirim', null),
                _Stat(all.where((n) => n.jenis == 'tinggi').length, 'tingkat tinggi', pal.lv2),
                _Stat(all.where((n) => n.jenis == 'offline').length, 'node tidak aktif', pal.off),
                _Stat(all.where((n) => n.attempts > 1).length, 'perlu kirim ulang', pal.lv1),
              ],
            ),
          const SizedBox(height: 14),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'semua', label: Text('Semua')),
              ButtonSegment(value: 'tinggi', label: Text('Tinggi')),
              ButtonSegment(value: 'offline', label: Text('Tidak aktif')),
            ],
            selected: {_type},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() {
              _type = s.first;
              _page = 1;
            }),
          ),
          const SizedBox(height: 10),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 24, label: Text('24 jam')),
              ButtonSegment(value: 72, label: Text('3 hari')),
              ButtonSegment(value: 168, label: Text('7 hari')),
            ],
            selected: {_hours},
            showSelectedIcon: false,
            onSelectionChanged: (s) {
              _hours = s.first;
              _page = 1;
              _load();
            },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String?>(
            initialValue: _node,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Saring node', isDense: true),
            items: [
              const DropdownMenuItem(value: null, child: Text('Semua node')),
              for (final n in _nodes) DropdownMenuItem(value: n.id, child: Text('${n.id} · ${n.nama}', overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() {
              _node = v;
              _page = 1;
            }),
          ),
          const SizedBox(height: 14),
          if (_error != null)
            ErrorBox(message: errorText(_error!), onRetry: () => _load())
          else if (view == null)
            const Skeleton(height: 240)
          else if (view.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Tidak ada notifikasi', style: TextStyle(fontWeight: FontWeight.w600, color: pal.ink)),
                  const SizedBox(height: 4),
                  Text(
                    'Tidak ada notifikasi ${_type == 'tinggi' ? 'tingkat tinggi ' : (_type == 'offline' ? 'node tidak aktif ' : '')}'
                    '${_node != null ? 'untuk $_node ' : ''}dalam $_hoursText terakhir.',
                    style: TextStyle(color: pal.ink2),
                  ),
                ]),
              ),
            )
          else ...[
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(children: [for (final n in view) _NotifTile(n: n, long: _hours > 24, onNode: () => _openNode(n.node))]),
            ),
            if (list!.length > _perPage) Pager(page: page, pages: pages, suffix: '${list.length} notifikasi', onChanged: (p) => setState(() => _page = p)),
          ],
        ]),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.n, this.label, this.c);
  final int n;
  final String label;
  final LevelColors? c;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
      decoration: BoxDecoration(color: pal.sheet, borderRadius: BorderRadius.circular(10), border: Border.all(color: pal.rule2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
        Text('$n', style: AppFonts.display(size: 22, color: pal.ink)),
        Row(children: [
          if (c != null) ...[LevelDot(colors: c!, size: 7), const SizedBox(width: 5)],
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: TextStyle(color: pal.ink2, fontSize: 12))),
        ]),
      ]),
    );
  }
}

/// Satu notifikasi: waktu, jenis, node, pesan, kanal, status kirim.
class _NotifTile extends StatelessWidget {
  const _NotifTile({required this.n, required this.long, required this.onNode});
  final AppNotification n;
  final bool long;
  final VoidCallback onNode;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final mono = AppFonts.mono(size: 12, color: pal.ink3);
    final retry = n.attempts > 1;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.rule2))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(long ? dateTime(n.t) : hhmm(n.t), style: AppFonts.mono(size: 12.5, color: pal.ink2)),
          n.jenis == 'tinggi' ? const LevelPill(level: 2, label: 'Tingkat tinggi') : const LevelPill(level: null, label: 'Node tidak aktif'),
          InkWell(
            onTap: onNode,
            child: Text(n.node, style: AppFonts.mono(size: 13, color: pal.accent, weight: FontWeight.w600).copyWith(decoration: TextDecoration.underline)),
          ),
        ]),
        const SizedBox(height: 6),
        Text(n.pesan, style: TextStyle(color: pal.ink)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('via ${n.kanal}', style: mono),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: retry ? pal.lv1.soft : pal.lv0.soft, borderRadius: BorderRadius.circular(6)),
            child: Text(retry ? 'Terkirim, percobaan ke-2' : 'Terkirim', style: TextStyle(color: retry ? pal.lv1.ink : pal.lv0.ink, fontSize: 12, fontWeight: FontWeight.w600)),
          ),
          Text(
            retry ? 'Gagal ${hhmm(n.failedAt!)} · dikirim ulang ${hhmm(n.sentAt!)}' : (n.sentAt == null ? '' : hhmm(n.sentAt!)),
            style: mono,
          ),
        ]),
      ]),
    );
  }
}
