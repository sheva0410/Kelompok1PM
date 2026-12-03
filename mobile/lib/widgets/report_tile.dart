import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import 'level.dart';

/// Satu baris laporan warga (.rlist li di web).
class ReportTile extends StatelessWidget {
  const ReportTile({super.key, required this.report});
  final Report report;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final r = report;
    final (fg, bg) = switch (r.status) {
      ReportStatus.baru => (pal.accent, pal.accentSoft),
      ReportStatus.diproses => (pal.lv1.ink, pal.lv1.soft),
      ReportStatus.selesai => (pal.lv0.ink, pal.lv0.soft),
    };
    final meta = AppFonts.mono(size: 12, color: pal.ink3);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.rule2))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          LevelPill(level: r.felt, label: feltNames[r.felt]),
          Text('#0${r.id}', style: meta),
          Text(r.node ?? 'titik tidak disebut', style: meta),
          Text(ago(r.t), style: meta),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
            child: Text(r.status.label, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
          ),
        ]),
        const SizedBox(height: 8),
        Text(r.text, style: TextStyle(color: pal.ink, height: 1.45)),
      ]),
    );
  }
}
