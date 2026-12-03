import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/api.dart';
import '../data/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import '../widgets/level.dart';
import '../widgets/states.dart';

/// Riwayat notifikasi 24 jam: node Tinggi 3 kali berturut-turut atau node tidak aktif.
class NotifikasiPage extends StatefulWidget {
  const NotifikasiPage({super.key});

  @override
  State<NotifikasiPage> createState() => _NotifikasiPageState();
}

class _NotifikasiPageState extends State<NotifikasiPage> {
  List<AppNotification>? _items;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await api.getNotifications(hours: 24);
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
    final pal = context.pal;
    return Scaffold(
      appBar: AppBar(title: const Text('Notifikasi')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
          Text('24 jam terakhir', style: TextStyle(color: pal.ink3, fontSize: 13)),
          const SizedBox(height: 10),
          if (_error != null)
            ErrorBox(message: errorText(_error!), onRetry: () {
              setState(() => _error = null);
              _load();
            })
          else if (_items == null)
            const Skeleton(height: 240)
          else
            Card(
              clipBehavior: Clip.antiAlias,
              child: _items!.isEmpty
                  ? const EmptyNote('Belum ada notifikasi.')
                  : Column(children: [
                      for (final n in _items!)
                        ListTile(
                          leading: LevelDot(colors: pal.level(n.level), size: 10),
                          minLeadingWidth: 12,
                          title: Text(n.pesan),
                          subtitle: Text(
                            '${dateTime(n.t)} · ${n.jenis == 'tinggi' ? 'tingkat tinggi' : 'node tidak aktif'}',
                            style: AppFonts.mono(size: 12, color: pal.ink3),
                          ),
                        ),
                    ]),
            ),
        ]),
      ),
    );
  }
}
