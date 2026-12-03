import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/api.dart';
import '../data/models.dart';
import '../widgets/report_tile.dart';
import '../widgets/states.dart';

/// Daftar laporan warga. Pengelola dan admin melihat semua laporan, warga hanya laporannya.
///
/// Bisa dilanjutkan (lihat web/frontend/lapor.html dan laporan.html):
/// - Warga: formulir kirim laporan (Api.createReport di web).
/// - Pengelola: ubah status Baru / Diproses / Selesai (Api.updateReport di web).
class LaporanPage extends StatefulWidget {
  const LaporanPage({super.key, required this.user});
  final User user;

  @override
  State<LaporanPage> createState() => _LaporanPageState();
}

class _LaporanPageState extends State<LaporanPage> {
  List<Report>? _items;
  Object? _error;
  ReportStatus? _filter;

  bool get _warga => widget.user.role == Role.warga;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await api.getReports();
      if (mounted) {
        setState(() {
          _items = r;
          _error = null;
        });
      }
    } catch (e) {
      if (handleAuthError(e) || !mounted) return;
      setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items?.where((r) => _filter == null || r.status == _filter).toList();
    return Scaffold(
      appBar: AppBar(title: Text(_warga ? 'Laporan saya' : 'Laporan warga')),
      floatingActionButton: _warga
          ? FloatingActionButton.extended(
              // TODO: buka formulir laporan (pilih tingkat bau, node, cerita singkat).
              onPressed: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Formulir laporan belum dibuat.'))),
              icon: const Icon(Icons.add),
              label: const Text('Laporkan bau'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
          if (!_warga)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final s in <ReportStatus?>[null, ...ReportStatus.values])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(s?.label ?? 'Semua'),
                      selected: _filter == s,
                      onSelected: (_) => setState(() => _filter = s),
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
          else if (items == null)
            const Skeleton(height: 240)
          else
            Card(
              clipBehavior: Clip.antiAlias,
              child: items.isEmpty
                  ? EmptyNote(_warga ? 'Anda belum pernah mengirim laporan.' : 'Tidak ada laporan.')
                  : Column(children: [for (final r in items) ReportTile(report: r)]),
            ),
        ]),
      ),
    );
  }
}
