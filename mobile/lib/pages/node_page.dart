import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/api.dart';
import '../data/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import '../widgets/deck.dart';
import '../widgets/level.dart';
import '../widgets/level_chart.dart';
import '../widgets/states.dart';

/// Detail satu node, mengikuti web/frontend/node.html.
///
/// Sudah ada: tingkat bau, tren, suhu dan kelembapan, grafik 1/6/24 jam, nilai 9 sensor terakhir.
/// Bisa dilanjutkan: grafik per sensor MQ, grafik suhu & kelembapan, ekspor CSV, histori.
class NodePage extends StatefulWidget {
  const NodePage({super.key, required this.node});
  final NodeStatus node;

  @override
  State<NodePage> createState() => _NodePageState();
}

class _NodePageState extends State<NodePage> {
  int _hours = 1;
  List<Reading>? _readings;
  Object? _error;
  late DateTime _from, _to;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _to = DateTime.now();
    _from = _to.subtract(Duration(hours: _hours));
    setState(() {
      _readings = null;
      _error = null;
    });
    try {
      final r = await api.getReadings(widget.node.id, _from, _to);
      if (mounted) setState(() => _readings = r);
    } catch (e) {
      if (handleAuthError(e) || !mounted) return;
      setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final n = widget.node;
    final lc = pal.level(n.level, active: n.active);
    final last = _readings != null && _readings!.isNotEmpty ? _readings!.last : null;

    return Scaffold(
      appBar: AppBar(title: Text('Node ${n.id}')),
      body: ListView(padding: EdgeInsets.zero, children: [
        Deck(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Tingkat bau', style: AppFonts.display(size: 22, color: pal.ink, weight: FontWeight.w600)),
            const SizedBox(height: 10),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 1, label: Text('1 jam')),
                ButtonSegment(value: 6, label: Text('6 jam')),
                ButtonSegment(value: 24, label: Text('24 jam')),
              ],
              selected: {_hours},
              showSelectedIcon: false,
              onSelectionChanged: (s) {
                _hours = s.first;
                _load();
              },
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 14, 12, 8),
                child: _error != null
                    ? ErrorBox(message: errorText(_error!), onRetry: _load)
                    : _readings == null
                        ? const Skeleton(height: 200)
                        : _readings!.isEmpty
                            ? const EmptyNote('Tidak ada data pada rentang ini.')
                            : LevelChart(readings: _readings!, from: _from, to: _to, height: 200, compact: false),
              ),
            ),
            const SizedBox(height: 22),
            Text('Sensor gas (Rs/R0)', style: AppFonts.display(size: 22, color: pal.ink, weight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text('Makin kecil nilainya, makin banyak gas. Sekitar 1 berarti udara bersih.', style: TextStyle(color: pal.ink3, fontSize: 13)),
            const SizedBox(height: 10),
            Card(
              child: last == null
                  ? const Padding(padding: EdgeInsets.all(16), child: Skeleton(height: 120))
                  : Column(children: [for (var j = 0; j < sensors.length; j++) _SensorRow(sensors[j], last.rel[j])]),
            ),
          ]),
        ),
      ]),
    );
  }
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
  const _SensorRow(this.s, this.value);
  final SensorInfo s;
  final double value;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    // Rs/R0 rendah = gas tinggi. Batas warna hanya untuk tampilan.
    final c = value < 0.55 ? pal.lv2 : (value < 0.8 ? pal.lv1 : pal.lv0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Row(children: [
        SizedBox(
          width: 110,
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
