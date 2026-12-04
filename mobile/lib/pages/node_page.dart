import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/api.dart';
import '../data/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import '../util/series.dart';
import '../util/share.dart';
import '../widgets/deck.dart';
import '../widgets/level.dart';
import '../widgets/level_chart.dart';
import '../widgets/line_chart.dart';
import '../widgets/states.dart';
import 'lapor_page.dart';

/// Warna garis 9 sensor MQ, urutan sama dengan [sensors].
const _sensorColors = [
  Color(0xFF2E67F8),
  Color(0xFF8E44AD),
  Color(0xFF16A085),
  Color(0xFFE67E22),
  Color(0xFFC0392B),
  Color(0xFF7F8C8D),
  Color(0xFFD4AC0D),
  Color(0xFF27AE60),
  Color(0xFFE84393),
];

/// Detail satu node, mengikuti web/frontend/node.html: tingkat bau, tren,
/// grafik tingkat bau, 9 sensor MQ, suhu & kelembapan, nilai terakhir, dan histori.
/// Rentang 1/6/24 jam (bawaan 6 jam) atau tanggal pilihan sendiri (maksimal 7 hari).
/// Pindah node lewat deret ID di atas. Warga: tombol Laporkan bau. Pengelola/admin:
/// Ekspor CSV. Admin: Hapus histori.
class NodePage extends StatefulWidget {
  const NodePage({super.key, required this.node});
  final NodeStatus node;

  @override
  State<NodePage> createState() => _NodePageState();
}

class _NodePageState extends State<NodePage> {
  static const _pageSize = 20;

  /// 1, 6, atau 24 jam. `null` berarti rentang tanggal pilihan sendiri.
  int? _hours = 6;
  late DateTime _from, _to;
  late NodeStatus _node = widget.node;
  List<NodeStatus> _all = const [];
  List<Reading>? _readings;
  List<Reading> _chart = const [];
  Object? _error;
  int _historyShown = _pageSize;
  bool _exporting = false;
  Timer? _timer;

  Role? get _role => appState.user?.role;

  @override
  void initState() {
    super.initState();
    _to = DateTime.now();
    _from = _to.subtract(const Duration(hours: 6));
    _load();
    // Diperbarui tiap 60 detik selama tidak memakai rentang tanggal pilihan
    _timer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (_hours != null) _load(quiet: true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (_hours != null) {
      _to = DateTime.now();
      _from = _to.subtract(Duration(hours: _hours!));
    }
    if (!quiet) {
      setState(() {
        _readings = null;
        _error = null;
        _historyShown = _pageSize;
      });
    }
    try {
      final res = await Future.wait([api.getStatus(), api.getReadings(_node.id, _from, _to)]);
      if (!mounted) return;
      final st = res[0] as TpsStatus, r = res[1] as List<Reading>;
      setState(() {
        _all = st.nodes;
        _node = st.node(_node.id) ?? _node;
        _readings = r;
        _chart = downsample(r, 240);
        _error = null;
      });
    } catch (e) {
      if (handleAuthError(e) || !mounted) return;
      if (quiet && _readings != null) return;
      setState(() => _error = e);
    }
  }

  void _switchNode(NodeStatus n) {
    if (n.id == _node.id) return;
    setState(() => _node = n);
    _load();
  }

  Future<void> _exportCsv() async {
    setState(() => _exporting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final f = await api.exportCsv(_node.id, _from, _to);
      if (f.rows == 0) {
        messenger.showSnackBar(SnackBar(content: Text('Tidak ada data pada $_rangeText, berkas tidak dibuat.')));
      } else {
        await shareCsv(f);
        messenger.showSnackBar(SnackBar(content: Text('${f.name} dibuat (${f.rows} baris).')));
      }
    } catch (e) {
      if (!handleAuthError(e)) messenger.showSnackBar(SnackBar(content: Text('Ekspor gagal: ${errorText(e)}')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _deleteHistory() async {
    final id = _node.id;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Hapus seluruh histori $id?'),
        content: const Text('Data yang dihapus tidak bisa dikembalikan.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: context.pal.danger), onPressed: () => Navigator.pop(c, true), child: const Text('Hapus')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await api.deleteReadings(id);
      messenger.showSnackBar(SnackBar(content: Text('Histori $id dihapus.')));
      nodesVersion.value++;
      _load();
    } catch (e) {
      if (!handleAuthError(e)) messenger.showSnackBar(SnackBar(content: Text('Gagal menghapus: ${errorText(e)}')));
    }
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: now.subtract(const Duration(days: 30)),
      lastDate: now,
      initialDateRange: DateTimeRange(start: _from, end: _to),
      helpText: 'Pilih rentang (maksimal 7 hari)',
      saveText: 'Terapkan',
    );
    if (picked == null || !mounted) return;
    final from = DateTime(picked.start.year, picked.start.month, picked.start.day);
    var to = DateTime(picked.end.year, picked.end.month, picked.end.day, 23, 59);
    if (to.isAfter(now)) to = now;
    if (to.difference(from) > const Duration(days: 7)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Rentang maksimal 7 hari. Pilih rentang yang lebih pendek.')));
      return;
    }
    _hours = null;
    _from = from;
    _to = to;
    _load();
  }

  String get _rangeText => _hours != null ? '$_hours jam terakhir' : '${dateTime(_from)} – ${dateTime(_to)}';

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final n = _node;
    final lc = pal.level(n.level, active: n.active);
    final rs = _readings;
    final last = rs != null && rs.isNotEmpty ? rs.last : null;
    final times = [for (final r in _chart) r.t];

    Widget chartCard(String title, String sub, Widget Function() chart, {double h = 200}) => _Section(
          title: title,
          sub: sub,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 14, 12, 10),
              child: _error != null
                  ? ErrorBox(message: errorText(_error!), onRetry: _load)
                  : rs == null
                      ? Skeleton(height: h)
                      : rs.isEmpty
                          ? EmptyNote(n.noData ? 'Node ini belum pernah mengirim data.' : 'Tidak ada pembacaan pada rentang $_rangeText. Coba pilih rentang lain.')
                          : chart(),
            ),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: Text('Node ${n.id}')),
      body: ListView(padding: EdgeInsets.zero, children: [
        Deck(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Pindah node (tab node di web)
            if (_all.length > 1) ...[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final x in _all)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _NodeTab(node: x, selected: x.id == n.id, onTap: () => _switchNode(x)),
                    ),
                ]),
              ),
              const SizedBox(height: 12),
            ],
            Text(n.nama, style: const TextStyle(color: AppPalette.deckInk2, fontSize: 14)),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: lc.gradient,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [BoxShadow(color: lc.glow, blurRadius: 40, offset: const Offset(0, 14))],
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('TINGKAT BAU', style: AppFonts.mono(size: 11, color: lc.on.withValues(alpha: .85)).copyWith(letterSpacing: 1.3)),
                const SizedBox(height: 4),
                Text(n.levelName.toUpperCase(), style: AppFonts.display(size: 46, color: lc.on)),
                const SizedBox(height: 8),
                Text(
                  n.lastT == null ? 'Belum ada data' : 'Pembacaan terakhir ${hhmm(n.lastT!)} (${ago(n.lastT!)})',
                  style: TextStyle(color: lc.on.withValues(alpha: .9), fontSize: 13),
                ),
              ]),
            ),
            const SizedBox(height: 12),
            Row(children: [
              _Fact('Tren', n.active ? TrendChip(trend: n.trend) : const Text('–', style: TextStyle(color: Colors.white))),
              _Fact('Suhu', Text('${num1(n.suhu)} °C', style: AppFonts.display(size: 20, color: Colors.white))),
              _Fact('Kelembapan', Text(n.rh == null ? '–' : '${n.rh!.round()}%', style: AppFonts.display(size: 20, color: Colors.white))),
            ]),
            if (_role == Role.warga) ...[
              const SizedBox(height: 14),
              Row(children: [
                const Expanded(child: Text('Mencium bau di sekitar titik ini?', style: TextStyle(color: AppPalette.deckInk, fontSize: 14))),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppPalette.deck1),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => LaporPage(initialNode: n.id))),
                  child: const Text('Laporkan bau'),
                ),
              ]),
            ],
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // Pilihan rentang waktu, berlaku untuk semua grafik dan histori
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 1, label: Text('1 jam')),
                ButtonSegment(value: 6, label: Text('6 jam')),
                ButtonSegment(value: 24, label: Text('24 jam')),
                ButtonSegment(value: 0, label: Text('Tanggal'), icon: Icon(Icons.date_range, size: 18)),
              ],
              selected: {_hours ?? 0},
              showSelectedIcon: false,
              onSelectionChanged: (s) {
                if (s.first == 0) {
                  _pickRange();
                } else {
                  _hours = s.first;
                  _load();
                }
              },
            ),
            const SizedBox(height: 6),
            Text(_rangeText, style: AppFonts.mono(size: 12, color: pal.ink3)),
            chartCard(
              'Tingkat bau',
              'Garis tangga; warna mengikuti tingkat',
              () => LevelChart(readings: _chart, from: _from, to: _to, height: 200, compact: false),
            ),
            chartCard(
              'Sensor gas MQ',
              'Rs/R0. Makin kecil nilainya, makin banyak gas',
              () => LineChart(
                times: times,
                from: _from,
                to: _to,
                digits: 2,
                height: 200,
                series: [for (var j = 0; j < sensors.length; j++) ChartSeries(sensors[j].name, _sensorColors[j], [for (final r in _chart) r.rel[j]])],
              ),
              h: 230,
            ),
            chartCard(
              'Suhu',
              '°C, sensor DHT22',
              () => LineChart(times: times, from: _from, to: _to, height: 140, series: [ChartSeries('Suhu', pal.lv2.base, [for (final r in _chart) r.suhu])]),
              h: 140,
            ),
            chartCard(
              'Kelembapan',
              '% RH, sensor DHT22',
              () => LineChart(times: times, from: _from, to: _to, height: 140, digits: 0, series: [ChartSeries('Kelembapan', pal.accent, [for (final r in _chart) r.rh])]),
              h: 140,
            ),
            _Section(
              title: 'Nilai sensor terakhir',
              sub: last == null ? '' : 'Pembacaan ${dateTime(last.t)}',
              child: Card(
                child: last == null
                    ? const Padding(padding: EdgeInsets.all(16), child: Skeleton(height: 120))
                    : Column(children: [for (var j = 0; j < sensors.length; j++) _SensorRow(sensors[j], last.rel[j], _sensorColors[j])]),
              ),
            ),
            _Section(
              title: 'Histori pembacaan',
              sub: rs == null ? '' : '${rs.length} pembacaan · terbaru di atas',
              action: _role == null || _role == Role.warga
                  ? null
                  : Wrap(spacing: 8, runSpacing: 8, children: [
                      FilledButton.icon(
                        onPressed: _exporting || rs == null ? null : _exportCsv,
                        icon: _exporting
                            ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.ios_share, size: 18),
                        label: const Text('Ekspor CSV'),
                      ),
                      if (_role == Role.admin)
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(foregroundColor: pal.danger, side: BorderSide(color: pal.danger)),
                          onPressed: _deleteHistory,
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: const Text('Hapus histori'),
                        ),
                    ]),
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: rs == null
                    ? const Padding(padding: EdgeInsets.all(16), child: Skeleton(height: 160))
                    : rs.isEmpty
                        ? const EmptyNote('Tidak ada data.')
                        : Column(children: [
                            for (final r in rs.reversed.take(_historyShown)) _HistoryRow(r),
                            if (_historyShown < rs.length)
                              TextButton(
                                onPressed: () => setState(() => _historyShown += _pageSize),
                                child: Text('Tampilkan $_pageSize lagi (${rs.length - _historyShown} tersisa)'),
                              ),
                          ]),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.sub, required this.child, this.action});
  final String title, sub;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: AppFonts.display(size: 21, color: context.pal.ink, weight: FontWeight.w600)),
          if (sub.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(sub, style: TextStyle(color: context.pal.ink3, fontSize: 13)),
          ],
          if (action != null) ...[const SizedBox(height: 10), action!],
          const SizedBox(height: 10),
          child,
        ]),
      );
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);
  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          margin: const EdgeInsets.only(right: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppPalette.deckGlass,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppPalette.deckLine),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: AppPalette.deckInk3, fontSize: 11.5)),
            const SizedBox(height: 6),
            value,
          ]),
        ),
      );
}

class _SensorRow extends StatelessWidget {
  const _SensorRow(this.s, this.value, this.color);
  final SensorInfo s;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    // Rs/R0 rendah = gas tinggi. Batas warna batang hanya untuk tampilan.
    final c = value < 0.55 ? pal.lv2 : (value < 0.8 ? pal.lv1 : pal.lv0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Row(children: [
        Container(width: 4, height: 30, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 10),
        SizedBox(
          width: 100,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.name, style: AppFonts.mono(size: 13, color: pal.ink, weight: FontWeight.w600)),
            Text(s.gas, style: TextStyle(color: pal.ink3, fontSize: 12)),
          ]),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: (value / 1.2).clamp(0, 1), minHeight: 8, color: c.base, backgroundColor: pal.rule2),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(width: 44, child: Text(num1(value, 2), textAlign: TextAlign.right, style: AppFonts.mono(size: 13, color: pal.ink))),
      ]),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow(this.r);
  final Reading r;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final mono = AppFonts.mono(size: 12.5, color: pal.ink2);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.rule2))),
      child: Row(children: [
        Expanded(child: Text(dateTime(r.t), style: mono, maxLines: 1, overflow: TextOverflow.ellipsis)),
        LevelPill(level: r.level),
        const SizedBox(width: 10),
        Text('${num1(r.suhu)}°', style: mono),
        SizedBox(width: 40, child: Text('${r.rh.round()}%', textAlign: TextAlign.right, style: mono)),
      ]),
    );
  }
}

/// Tombol ID node dengan titik warna tingkat bau.
class _NodeTab extends StatelessWidget {
  const _NodeTab({required this.node, required this.selected, required this.onTap});
  final NodeStatus node;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pal.level(node.level, active: node.active);
    return Semantics(
      selected: selected,
      button: true,
      label: 'Node ${node.id}, ${node.levelName}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? Colors.white.withValues(alpha: .14) : AppPalette.deckGlass,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? Colors.white.withValues(alpha: .7) : AppPalette.deckLine),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            LevelDot(colors: c, size: 8),
            const SizedBox(width: 6),
            Text(node.id, style: AppFonts.mono(size: 13, color: Colors.white, weight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }
}
