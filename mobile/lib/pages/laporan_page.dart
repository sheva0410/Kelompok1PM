import 'dart:async';
import 'dart:io';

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
import '../widgets/report_tile.dart';
import '../widgets/states.dart';
import 'node_page.dart';

/// Laporan warga untuk pengelola dan admin, mengikuti web/frontend/laporan.html:
/// saring status (bawaan: Baru), 5 laporan per halaman, tombol Proses / Selesai / Buka lagi.
class LaporanPage extends StatefulWidget {
  const LaporanPage({super.key});

  @override
  State<LaporanPage> createState() => _LaporanPageState();
}

class _LaporanPageState extends State<LaporanPage> {
  static const _perPage = 5;

  List<Report>? _all;
  Object? _error;

  /// `null` = Semua.
  ReportStatus? _filter = ReportStatus.baru;
  int _page = 1;
  int? _busyId;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => _load());
    reportsVersion.addListener(_load);
  }

  @override
  void dispose() {
    _timer?.cancel();
    reportsVersion.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await api.getReports();
      if (mounted) {
        setState(() {
          _all = r;
          _error = null;
        });
      }
    } catch (e) {
      if (handleAuthError(e) || !mounted) return;
      if (_all != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal memuat ulang laporan: ${errorText(e)}')));
      } else {
        setState(() => _error = e);
      }
    }
  }

  Future<void> _setStatus(Report r, ReportStatus to) async {
    setState(() => _busyId = r.id);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await api.updateReport(r.id, to);
      messenger.showSnackBar(SnackBar(content: Text('Laporan #0${r.id} sekarang ${to.label}.')));
      reportsVersion.value++;
    } catch (e) {
      if (handleAuthError(e)) return;
      messenger.showSnackBar(SnackBar(content: Text('Status laporan #0${r.id} belum berubah: ${errorText(e)}')));
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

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
    final list = all?.where((r) => _filter == null || r.status == _filter).toList();
    final pages = list == null ? 1 : (list.length / _perPage).ceil().clamp(1, 1 << 20);
    final page = _page.clamp(1, pages);
    final view = list?.skip((page - 1) * _perPage).take(_perPage).toList();
    int count(ReportStatus? s) => all?.where((r) => s == null || r.status == s).length ?? 0;

    return Scaffold(
      appBar: AppBar(title: const Text('Laporan warga'), actions: const [ProfileButton()]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
          Text('Tindak lanjuti keluhan bau dari warga sekitar TPS.', style: TextStyle(color: pal.ink2)),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final s in <ReportStatus?>[null, ...ReportStatus.values])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('${s?.label ?? 'Semua'}  ${count(s)}'),
                    selected: _filter == s,
                    onSelected: (_) => setState(() {
                      _filter = s;
                      _page = 1;
                    }),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 12),
          if (_error != null)
            ErrorBox(message: errorText(_error!), onRetry: () {
              setState(() => _error = null);
              _load();
            })
          else if (view == null)
            for (var i = 0; i < 3; i++) const Padding(padding: EdgeInsets.only(bottom: 10), child: Skeleton(height: 120))
          else if (view.isEmpty)
            Card(child: EmptyNote(_filter == ReportStatus.baru ? 'Tidak ada laporan baru.' : 'Tidak ada laporan di kategori ini.'))
          else ...[
            for (final r in view)
              _ReportCard(
                report: r,
                busy: _busyId == r.id,
                onStatus: (to) => _setStatus(r, to),
                onNode: r.node == null ? null : () => _openNode(r.node!),
              ),
            if (list!.length > _perPage)
              Pager(page: page, pages: pages, onChanged: (p) => setState(() => _page = p)),
          ],
        ]),
      ),
    );
  }
}

/// Foto dari server berupa URL; di data contoh berupa path file di HP.
ImageProvider _photo(String p) => p.startsWith('http') ? NetworkImage(p) : FileImage(File(p));

/// Satu laporan dengan semua kolom tabel di web.
class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.report, required this.busy, required this.onStatus, this.onNode});
  final Report report;
  final bool busy;
  final ValueChanged<ReportStatus> onStatus;
  final VoidCallback? onNode;

  void _viewPhoto(BuildContext context) => showDialog<void>(
        context: context,
        builder: (c) => Dialog(
          clipBehavior: Clip.antiAlias,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Image(
              image: _photo(report.photo!),
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const Padding(padding: EdgeInsets.all(24), child: Text('Foto tidak bisa dimuat.')),
            ),
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Tutup')),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final r = report;
    final label = TextStyle(color: pal.ink3, fontSize: 12);
    final (to, text, primary) = switch (r.status) {
      ReportStatus.baru => (ReportStatus.diproses, 'Proses', true),
      ReportStatus.diproses => (ReportStatus.selesai, 'Selesai', true),
      ReportStatus.selesai => (ReportStatus.diproses, 'Buka lagi', false),
    };
    final action = busy
        ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.4))
        : Text(text);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text('${dateTime(r.t)} · ${r.pelapor}', style: AppFonts.mono(size: 12.5, color: pal.ink2), overflow: TextOverflow.ellipsis),
            ),
            StatusChip(status: r.status),
          ]),
          if (r.by != null) Align(alignment: Alignment.centerRight, child: Text('oleh ${r.by}', style: label)),
          const SizedBox(height: 10),
          Wrap(spacing: 16, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            _Field('Titik', onNode == null
                ? Text('tidak disebut', style: TextStyle(color: pal.ink3))
                : InkWell(
                    onTap: onNode,
                    child: Text(r.node!, style: AppFonts.mono(size: 13.5, color: pal.accent, weight: FontWeight.w600).copyWith(decoration: TextDecoration.underline)),
                  )),
            _Field('Dirasakan', LevelPill(level: r.felt, label: feltNames[r.felt])),
            _Field('Sensor saat itu', r.sensorLevel == null ? Text('–', style: TextStyle(color: pal.ink3)) : LevelPill(level: r.sensorLevel!)),
          ]),
          const SizedBox(height: 10),
          Text(r.text, style: TextStyle(color: pal.ink, height: 1.45)),
          const SizedBox(height: 12),
          Row(children: [
            if (r.photo != null)
              InkWell(
                onTap: () => _viewPhoto(context),
                borderRadius: BorderRadius.circular(6),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image(
                    image: _photo(r.photo!),
                    width: 56,
                    height: 56,
                    fit: BoxFit.cover,
                    semanticLabel: 'Foto laporan #0${r.id}',
                    errorBuilder: (_, _, _) => Icon(Icons.broken_image_outlined, color: pal.ink3),
                  ),
                ),
              ),
            const Spacer(),
            primary
                ? FilledButton(onPressed: busy ? null : () => onStatus(to), child: action)
                : OutlinedButton(onPressed: busy ? null : () => onStatus(to), child: action),
          ]),
        ]),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.child);
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(label, style: TextStyle(color: context.pal.ink3, fontSize: 12)),
        const SizedBox(height: 4),
        child,
      ]);
}
