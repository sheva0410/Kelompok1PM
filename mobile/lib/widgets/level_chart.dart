import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

import '../data/models.dart';
import '../theme/app_colors.dart';
import '../util/format.dart';

/// Grafik tangga tingkat bau (0–2) terhadap waktu. Garis berwarna hijau, kuning,
/// atau merah sesuai tingkatnya, seperti grafik mini di kartu node web.
class LevelChart extends StatelessWidget {
  const LevelChart({super.key, required this.readings, required this.from, required this.to, this.height = 54, this.compact = true});

  final List<Reading> readings;
  final DateTime from, to;
  final double height;

  /// `false` menampilkan sumbu dan label waktu.
  final bool compact;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(painter: _LevelChartPainter(readings, from, to, context.pal, compact)),
      );
}

class _LevelChartPainter extends CustomPainter {
  _LevelChartPainter(this.readings, this.from, this.to, this.pal, this.compact);

  final List<Reading> readings;
  final DateTime from, to;
  final AppPalette pal;
  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    final m = compact ? const EdgeInsets.fromLTRB(2, 6, 6, 4) : const EdgeInsets.fromLTRB(52, 10, 10, 22);
    final plot = Rect.fromLTRB(m.left, m.top, size.width - m.right, size.height - m.bottom);
    final t0 = from.millisecondsSinceEpoch.toDouble(), t1 = to.millisecondsSinceEpoch.toDouble();
    double x(DateTime t) => plot.left + (t.millisecondsSinceEpoch - t0) / (t1 - t0) * plot.width;
    double y(num v) => plot.bottom - (v + 0.4) / 2.8 * plot.height;

    // Garis bantu tiap tingkat
    final grid = Paint()
      ..color = pal.rule2
      ..strokeWidth = 1;
    for (var lv = 0; lv < 3; lv++) {
      canvas.drawLine(Offset(plot.left, y(lv)), Offset(plot.right, y(lv)), grid);
      if (!compact) _label(canvas, levelNames[lv], Offset(plot.left - 8, y(lv)), alignRight: true);
    }
    if (!compact) {
      for (var i = 0; i <= 3; i++) {
        final t = DateTime.fromMillisecondsSinceEpoch((t0 + (t1 - t0) * i / 3).round());
        _label(canvas, t1 - t0 > 26 * 3600 * 1000 ? dayMonth(t) : hhmm(t), Offset(x(t), plot.bottom + 12), center: true);
      }
    }
    if (readings.isEmpty) return;

    // Garis tangga, satu ruas per pembacaan dengan warna tingkatnya
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = compact ? 2 : 2.4
      ..strokeCap = StrokeCap.round;
    final fill = Paint();
    for (var i = 0; i < readings.length; i++) {
      final r = readings[i];
      final xa = x(r.t);
      final xb = i + 1 < readings.length ? x(readings[i + 1].t) : x(r.t) + 1;
      final c = pal.level(r.level);
      final yy = y(r.level);
      fill.shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [c.base.withValues(alpha: .22), c.base.withValues(alpha: 0)],
      ).createShader(Rect.fromLTRB(xa, yy, xb, plot.bottom));
      canvas.drawRect(Rect.fromLTRB(xa, yy, xb, plot.bottom), fill);
      canvas.drawLine(Offset(xa, yy), Offset(xb, yy), line..color = c.base);
      if (i + 1 < readings.length && readings[i + 1].level != r.level) {
        canvas.drawLine(Offset(xb, yy), Offset(xb, y(readings[i + 1].level)), line..color = pal.level(readings[i + 1].level).base);
      }
    }
    final last = readings.last;
    final lc = pal.level(last.level);
    canvas.drawCircle(Offset(x(last.t), y(last.level)), 3.5, Paint()..color = lc.base);
    canvas.drawCircle(Offset(x(last.t), y(last.level)), 3.5, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = pal.sheet);
  }

  void _label(Canvas canvas, String s, Offset p, {bool alignRight = false, bool center = false}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: GoogleFonts.ibmPlexMono(fontSize: 10.5, color: pal.ink3)),
      textDirection: TextDirection.ltr,
    )..layout();
    final double dx = alignRight ? -tp.width : (center ? -tp.width / 2 : 0);
    tp.paint(canvas, p + Offset(dx, -tp.height / 2));
  }

  @override
  bool shouldRepaint(_LevelChartPainter old) => old.readings != readings || old.pal != pal || old.from != from;
}
