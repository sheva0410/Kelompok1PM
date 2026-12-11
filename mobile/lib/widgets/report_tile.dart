import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import 'level.dart';

/// Label status laporan: Baru (biru), Diproses (kuning), Selesai (hijau).
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status});
  final ReportStatus status;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final (fg, bg) = switch (status) {
      ReportStatus.baru => (pal.accent, pal.accentSoft),
      ReportStatus.diproses => (pal.lv1.ink, pal.lv1.soft),
      ReportStatus.selesai => (pal.lv0.ink, pal.lv0.soft),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(status.label, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

/// Satu baris laporan warga (.rlist li di web). Ketuk untuk membuka detail bila [onTap] diisi.
class ReportTile extends StatelessWidget {
  const ReportTile({super.key, required this.report, this.onTap, this.maxLines, this.showDate = false});
  final Report report;
  final VoidCallback? onTap;

  /// Tampilkan tanggal dan jam, bukan "x mnt lalu".
  final bool showDate;

  /// Batas baris teks laporan di daftar. `null` = tampil penuh.
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final r = report;
    final meta = AppFonts.mono(size: 12, color: pal.ink3);
    return InkWell(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.rule2))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            LevelPill(level: r.felt, label: feltNames[r.felt]),
            Text('#0${r.id}', style: meta),
            Text(r.node ?? 'titik tidak disebut', style: meta),
            Text(showDate ? dateTime(r.t) : ago(r.t), style: meta),
            StatusChip(status: r.status),
            if (r.photo != null) Icon(Icons.photo_outlined, size: 16, color: pal.ink3, semanticLabel: 'ada foto'),
          ]),
          const SizedBox(height: 8),
          Text(r.text, maxLines: maxLines, overflow: maxLines == null ? null : TextOverflow.ellipsis, style: TextStyle(color: pal.ink, height: 1.45)),
        ]),
      ),
    );
  }
}
