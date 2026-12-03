import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Label berwarna tingkat bau (.pill di web).
class LevelPill extends StatelessWidget {
  const LevelPill({super.key, required this.level, this.active = true, this.label});

  final int? level;
  final bool active;

  /// Teks pengganti, misalnya "Sangat menyengat" untuk laporan warga.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = context.pal.level(level, active: active);
    final text = label ?? (!active || level == null ? 'Tidak aktif' : levelNames[level!]);
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 3, 10, 3),
      decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        LevelDot(colors: c, size: 7),
        const SizedBox(width: 6),
        Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.ink)),
      ]),
    );
  }
}

class LevelDot extends StatelessWidget {
  const LevelDot({super.key, required this.colors, this.size = 8});
  final LevelColors colors;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: colors.gradient,
          boxShadow: [BoxShadow(color: colors.base.withValues(alpha: .25), spreadRadius: 3)],
        ),
      );
}

/// Tren 15 pembacaan terakhir (.trend di web).
class TrendChip extends StatelessWidget {
  const TrendChip({super.key, required this.trend});
  final Trend trend;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final (text, fg, bg) = switch (trend) {
      Trend.naik => ('↑ naik', pal.lv2.ink, pal.lv2.soft),
      Trend.turun => ('↓ turun', pal.lv0.ink, pal.lv0.soft),
      Trend.stabil => ('→ stabil', pal.ink2, pal.paper2),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: AppFonts.mono(size: 12.5, color: fg)),
    );
  }
}
