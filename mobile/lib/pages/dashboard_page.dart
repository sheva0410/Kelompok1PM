import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/api.dart';
import '../data/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import '../widgets/deck.dart';
import '../widgets/denah.dart';
import '../widgets/level.dart';
import '../widgets/level_chart.dart';
import '../widgets/profile_button.dart';
import '../widgets/report_tile.dart';
import '../widgets/states.dart';
import '../widgets/tour.dart';
import 'node_page.dart';

/// Data yang dimuat sekaligus untuk dashboard.
class _DashData {
  _DashData(this.status, this.notifs, this.reports, this.series, this.from, this.to);
  final TpsStatus status;
  final List<AppNotification> notifs;
  final List<Report> reports;

  /// Pembacaan 60 menit terakhir per node, urutan sama dengan status.nodes.
  final List<List<Reading>> series;
  final DateTime from, to;
}

/// Beranda, mengikuti web/frontend/dashboard.html.
/// Pengelola dan admin melihat status TPS; warga melihat kondisi bau dan laporannya.
class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key, required this.user, required this.openReports, required this.openNotifs});
  final User user;

  /// Warga: menu Laporkan bau. Pengelola/admin: menu Laporan warga.
  final VoidCallback openReports;
  final VoidCallback openNotifs;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  _DashData? _data;
  Object? _error;
  Timer? _timer;

  bool get _warga => widget.user.role == Role.warga;

  @override
  void initState() {
    super.initState();
    _load();
    // Tabel 5.5: data diperbarui otomatis tiap 60 detik
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => _load());
    reportsVersion.addListener(_load);
    nodesVersion.addListener(_load);
    tourRequest.addListener(_tour);
  }

  @override
  void dispose() {
    _timer?.cancel();
    reportsVersion.removeListener(_load);
    nodesVersion.removeListener(_load);
    tourRequest.removeListener(_tour);
    super.dispose();
  }

  bool _tourChecked = false;

  void _tour() {
    if (mounted) showTour(context, widget.user);
  }

  // Panduan pengguna baru: sekali per akun, setelah data pertama tampil (sama dengan web).
  Future<void> _maybeTour() async {
    if (_tourChecked) return;
    _tourChecked = true;
    if (await tourSeen(widget.user)) return;
    await Future<void>.delayed(const Duration(milliseconds: 500));
    _tour();
  }

  Future<void> _load() async {
    try {
      final st = await api.getStatus();
      final to = DateTime.now();
      final from = to.subtract(const Duration(minutes: 60));
      final res = await Future.wait([
        api.getNotifications(),
        api.getReports(),
        Future.wait([for (final n in st.nodes) api.getReadings(n.id, from, to)]),
      ]);
      if (!mounted) return;
      setState(() {
        _data = _DashData(st, res[0] as List<AppNotification>, res[1] as List<Report>, res[2] as List<List<Reading>>, from, to);
        _error = null;
      });
      _maybeTour();
    } catch (e) {
      if (handleAuthError(e) || !mounted) return;
      if (_data != null) {
        // Pembaruan otomatis gagal: data lama tetap tampil
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memperbarui data. Menampilkan data pukul ${hhmm(_data!.status.updatedAt)}.')),
        );
      } else {
        setState(() => _error = e);
      }
    }
  }

  void _openNode(NodeStatus n) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => NodePage(node: n)));

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Deck(
            padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 8, 12, 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(
                        'TPS TERMINAL RAJABASA · ${d?.status.nodes.length ?? 4} NODE · 9 SENSOR GAS',
                        style: AppFonts.mono(size: 11, color: AppPalette.deckInk3).copyWith(letterSpacing: 1.2),
                      ),
                      const SizedBox(height: 6),
                      Text(_warga ? 'Halo, ${widget.user.username}' : 'Dashboard pemantauan', style: AppFonts.display(size: 30, color: Colors.white)),
                      const SizedBox(height: 4),
                      _UpdatedText(d?.status.updatedAt),
                    ]),
                  ),
                ),
                const ProfileButton(onDeck: true),
              ]),
              const SizedBox(height: 16),
              if (_error != null && d == null)
                ErrorBox(dark: true, message: errorText(_error!), onRetry: () {
                  setState(() => _error = null);
                  _load();
                })
              else if (d == null) ...[
                const Skeleton(height: 150, dark: true),
                const SizedBox(height: 12),
                const Skeleton(height: 200, dark: true),
              ] else ...[
                _warga ? _WargaHero(status: d.status, onReport: widget.openReports) : _StatusCard(status: d.status, notifs: d.notifs, onNotifs: widget.openNotifs),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Denah(nodes: d.status.nodes, onNodeTap: _openNode),
                ),
                const SizedBox(height: 6),
                const Text('Ketuk node pada denah untuk melihat detail.', style: TextStyle(color: AppPalette.deckInk3, fontSize: 12)),
              ],
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _SectionTitle(_warga ? 'Titik pemantau' : 'Kondisi tiap node', 'Tingkat bau 60 menit terakhir · tren dari 15 pembacaan'),
              const SizedBox(height: 12),
              if (d == null && _error == null)
                for (var i = 0; i < 4; i++) const Padding(padding: EdgeInsets.only(bottom: 12), child: Skeleton(height: 150))
              else if (d != null)
                _NodeGrid(data: d, onTap: _openNode),
              const SizedBox(height: 12),
              if (d != null) ...[
                _SectionTitle(_warga ? 'Laporan saya' : 'Laporan warga terbaru', _warga ? 'Status laporan yang Anda kirim' : '${d.reports.where((r) => r.status == ReportStatus.baru).length} baru'),
                const SizedBox(height: 10),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(children: [
                    if (d.reports.isEmpty)
                      EmptyNote(_warga ? 'Anda belum pernah mengirim laporan.' : 'Belum ada laporan.')
                    else
                      for (final r in d.reports.take(_warga ? 3 : 4)) ReportTile(report: r),
                    TextButton(onPressed: widget.openReports, child: Text(_warga ? 'Lihat semua' : 'Buka semua laporan')),
                  ]),
                ),
                if (_warga) ...[
                  const SizedBox(height: 20),
                  const _SectionTitle('Pemberitahuan', 'Peringatan bau tinggi dan alat yang terputus'),
                  const SizedBox(height: 10),
                  Card(
                    child: d.notifs.isEmpty
                        ? const EmptyNote('Belum ada pemberitahuan.')
                        : Column(children: [for (final n in d.notifs.take(4)) _NotifRow(n)]),
                  ),
                ],
              ],
            ]),
          ),
        ],
      ),
    );
  }
}

/// "Diperbarui 12 dtk lalu", diperbarui sendiri tiap detik tanpa membangun ulang seluruh halaman.
class _UpdatedText extends StatefulWidget {
  const _UpdatedText(this.at);
  final DateTime? at;

  @override
  State<_UpdatedText> createState() => _UpdatedTextState();
}

class _UpdatedTextState extends State<_UpdatedText> {
  late final Timer _t = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(
        'Diperbarui ${widget.at == null ? '–' : ago(widget.at!)} · otomatis tiap 60 detik',
        style: const TextStyle(color: AppPalette.deckInk2, fontSize: 13),
      );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, this.sub);
  final String title, sub;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: AppFonts.display(size: 22, color: context.pal.ink, weight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text(sub, style: TextStyle(color: context.pal.ink3, fontSize: 13)),
      ]);
}

/* ---------- pengelola & admin ---------- */

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.status, required this.notifs, required this.onNotifs});
  final TpsStatus status;
  final List<AppNotification> notifs;
  final VoidCallback onNotifs;

  String get _headline {
    final st = status;
    return switch (st.level) {
      2 => '${st.worst.join(', ')} butuh tindakan. Tingkat bau tinggi di ${st.node(st.worst.first)!.nama.toLowerCase()}.',
      1 => 'Bau mulai terasa di ${st.worst.join(', ')}. Pantau tren dalam 15 menit ke depan.',
      0 => 'Semua node aktif mencatat tingkat bau rendah.',
      _ => 'Tidak ada node yang mengirim data.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final lc = pal.level(status.level);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppPalette.deckGlass,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppPalette.deckLine),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          decoration: BoxDecoration(gradient: lc.gradient, boxShadow: [BoxShadow(color: lc.glow, blurRadius: 40, offset: const Offset(0, 14))]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('STATUS TPS', style: AppFonts.mono(size: 11, color: lc.on.withValues(alpha: .85)).copyWith(letterSpacing: 1.3)),
            const SizedBox(height: 4),
            Text((status.level == null ? 'Tidak aktif' : levelNames[status.level!]).toUpperCase(), style: AppFonts.display(size: 48, color: lc.on)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(_headline, style: const TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w600, height: 1.4)),
            const SizedBox(height: 12),
            Row(children: [
              _Count(status.counts[2], 'tinggi', pal.lv2),
              _Count(status.counts[1], 'sedang', pal.lv1),
              _Count(status.counts[0], 'rendah', pal.lv0),
              _Count(status.offline, 'nonaktif', pal.off),
            ]),
            for (final n in notifs.take(2)) ...[
              const SizedBox(height: 8),
              _AlertRow(n),
            ],
            const SizedBox(height: 10),
            Row(children: [
              const Expanded(
                child: Text('Status TPS = node aktif dengan tingkat bau tertinggi', style: TextStyle(color: AppPalette.deckInk3, fontSize: 12)),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                onPressed: onNotifs,
                child: const Text('Semua notifikasi'),
              ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.n, this.label, this.c);
  final int n;
  final String label;
  final LevelColors c;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.fromLTRB(8, 8, 6, 7),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .03),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppPalette.deckLine),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$n', style: AppFonts.display(size: 24, color: Colors.white)),
            const SizedBox(height: 4),
            Row(children: [
              LevelDot(colors: c, size: 6),
              const SizedBox(width: 5),
              Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppPalette.deckInk2, fontSize: 11))),
            ]),
          ]),
        ),
      );
}

class _AlertRow extends StatelessWidget {
  const _AlertRow(this.n);
  final AppNotification n;

  @override
  Widget build(BuildContext context) {
    final c = context.pal.level(n.level);
    return Container(
      padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .035),
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: c.a, width: 3)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(hhmm(n.t), style: AppFonts.mono(size: 12, color: AppPalette.deckInk2)),
        const SizedBox(width: 10),
        Expanded(child: Text(n.pesan, style: const TextStyle(color: AppPalette.deckInk, fontSize: 13.5))),
      ]),
    );
  }
}

/// Satu pemberitahuan di Beranda warga.
class _NotifRow extends StatelessWidget {
  const _NotifRow(this.n);
  final AppNotification n;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.rule2))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 5), child: LevelDot(colors: pal.level(n.level, active: n.level != null), size: 8)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(n.pesan, style: TextStyle(color: pal.ink)),
            const SizedBox(height: 2),
            Text(hhmm(n.t), style: AppFonts.mono(size: 12, color: pal.ink3)),
          ]),
        ),
      ]),
    );
  }
}

/* ---------- warga ---------- */

class _WargaHero extends StatelessWidget {
  const _WargaHero({required this.status, required this.onReport});
  final TpsStatus status;
  final VoidCallback onReport;

  @override
  Widget build(BuildContext context) {
    final st = status;
    final lc = context.pal.level(st.level);
    final w = st.worst.isEmpty ? null : st.node(st.worst.first);
    final msg = switch (st.level) {
      2 => 'Bau menyengat di ${w!.nama.toLowerCase()}. Kurangi waktu di dekat sisi itu dan tutup jendela jika rumah Anda dekat TPS.',
      1 => 'Bau mulai tercium di ${w!.nama.toLowerCase()}. Belum parah, tetapi bisa mengganggu.',
      0 => 'Bau di sekitar TPS tidak mengganggu saat ini.',
      _ => 'Alat pemantau belum mengirim data. Coba lagi beberapa menit lagi.',
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      decoration: BoxDecoration(
        gradient: lc.gradient,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [BoxShadow(color: lc.glow, blurRadius: 50, offset: const Offset(0, 18))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('KONDISI SEKARANG', style: AppFonts.mono(size: 11.5, color: lc.on.withValues(alpha: .85)).copyWith(letterSpacing: 1.3)),
        const SizedBox(height: 6),
        Text(st.level == null ? 'TIDAK ADA DATA' : 'BAU ${levelNames[st.level!].toUpperCase()}', style: AppFonts.display(size: 48, color: lc.on)),
        const SizedBox(height: 10),
        Text(msg, style: TextStyle(color: lc.on, fontSize: 15, height: 1.45)),
        const SizedBox(height: 14),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppPalette.deck1),
          onPressed: onReport,
          child: const Text('Laporkan bau'),
        ),
      ]),
    );
  }
}

/* ---------- kartu node ---------- */

class _NodeGrid extends StatelessWidget {
  const _NodeGrid({required this.data, required this.onTap});
  final _DashData data;
  final ValueChanged<NodeStatus> onTap;

  @override
  Widget build(BuildContext context) {
    final nodes = data.status.nodes;
    return LayoutBuilder(builder: (context, box) {
      // HP: satu kolom. Tablet atau layar lebar: dua kolom.
      final cols = box.maxWidth >= 560 ? 2 : 1;
      final w = (box.maxWidth - (cols - 1) * 12) / cols;
      return Wrap(spacing: 12, runSpacing: 12, children: [
        for (var i = 0; i < nodes.length; i++)
          SizedBox(width: w, child: _NodeCard(node: nodes[i], readings: data.series[i], from: data.from, to: data.to, onTap: () => onTap(nodes[i]))),
      ]);
    });
  }
}

class _NodeCard extends StatelessWidget {
  const _NodeCard({required this.node, required this.readings, required this.from, required this.to, required this.onTap});
  final NodeStatus node;
  final List<Reading> readings;
  final DateTime from, to;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final n = node;
    final lc = pal.level(n.level, active: n.active);
    final facts = n.noData
        ? 'Belum mengirim data'
        : n.active
            ? '${num1(n.suhu)} °C · ${n.rh!.round()}% RH'
            : 'Data terakhir ${n.lastT == null ? '–' : hhmm(n.lastT!)}';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(height: 4, decoration: BoxDecoration(gradient: LinearGradient(colors: [lc.a, lc.b]))),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: pal.paper2, borderRadius: BorderRadius.circular(6)),
                  child: Text(n.id, style: AppFonts.mono(size: 13, color: pal.ink, weight: FontWeight.w600)),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(n.nama, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: pal.ink2, fontSize: 13.5))),
              ]),
              const SizedBox(height: 10),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: Text(n.levelName.toUpperCase(), style: AppFonts.display(size: 30, color: lc.ink))),
                if (n.active) TrendChip(trend: n.trend),
              ]),
              const SizedBox(height: 8),
              LevelChart(readings: readings, from: from, to: to),
              const SizedBox(height: 6),
              Text(facts, style: AppFonts.mono(size: 12.5, color: pal.ink3)),
            ]),
          ),
        ]),
      ),
    );
  }
}
