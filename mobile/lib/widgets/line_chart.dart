import 'dart:math' as math;

import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Satu garis pada [LineChart]. [values] sejajar dengan `times` milik grafik.
class ChartSeries {
  const ChartSeries(this.label, this.color, this.values);
  final String label;
  final Color color;
  final List<double> values;
}

/// Grafik garis sederhana untuk nilai sensor, suhu, dan kelembapan.
class LineChart extends StatelessWidget {
  const LineChart({
    super.key,
    required this.times,
    required this.series,
    required this.from,
    required this.to,
    this.height = 180,
    this.digits = 1,
    this.legend = true,
  });

  final List<DateTime> times;
  final List<ChartSeries> series;
  final DateTime from, to;
  final double height;

  /// Jumlah angka di belakang koma pada label sumbu Y.
  final int digits;
  final bool legend;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(painter: _LinePainter(times, series, from, to, pal, digits)),
      ),
      if (legend && series.length > 1) ...[
        const SizedBox(height: 8),
        Wrap(spacing: 12, runSpacing: 6, children: [
          for (final s in series)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 12, height: 3, decoration: BoxDecoration(color: s.color, borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 5),
              Text(s.label, style: GoogleFonts.ibmPlexMono(fontSize: 11.5, color: pal.ink2)),
            ]),
        ]),
      ],
    ]);
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.times, this.series, this.from, this.to, this.pal, this.digits);
  final List<DateTime> times;
  final List<ChartSeries> series;
  final DateTime from, to;
  final AppPalette pal;
  final int digits;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Rect.fromLTRB(44, 8, size.width - 8, size.height - 20);
    var lo = double.infinity, hi = -double.infinity;
    for (final s in series) {
      for (final v in s.values) {
        lo = math.min(lo, v);
        hi = math.max(hi, v);
      }
    }
    if (!lo.isFinite) return;
    if (hi - lo < 1e-6) {
      lo -= 1;
      hi += 1;
    }
    final pad = (hi - lo) * 0.08;
    lo -= pad;
    hi += pad;

    final t0 = from.millisecondsSinceEpoch.toDouble(), t1 = to.millisecondsSinceEpoch.toDouble();
    double x(DateTime t) => plot.left + (t.millisecondsSinceEpoch - t0) / (t1 - t0) * plot.width;
    double y(double v) => plot.bottom - (v - lo) / (hi - lo) * plot.height;

    final grid = Paint()
      ..color = pal.rule2
      ..strokeWidth = 1;
    final num = NumberFormat.decimalPatternDigits(locale: 'id_ID', decimalDigits: digits);
    for (var i = 0; i <= 3; i++) {
      final v = lo + (hi - lo) * i / 3;
      canvas.drawLine(Offset(plot.left, y(v)), Offset(plot.right, y(v)), grid);
      _label(canvas, num.format(v), Offset(plot.left - 6, y(v)), right: true);
    }
    // Rentang lebih dari sehari: label tanggal, selain itu jam.
    final fmt = DateFormat(t1 - t0 > 26 * 3600 * 1000 ? 'd MMM' : 'HH.mm', 'id_ID');
    for (var i = 0; i <= 3; i++) {
      final t = DateTime.fromMillisecondsSinceEpoch((t0 + (t1 - t0) * i / 3).round());
      _label(canvas, fmt.format(t), Offset(x(t), plot.bottom + 11), center: true);
    }

    canvas.save();
    canvas.clipRect(plot.inflate(2));
    for (final s in series) {
      final path = Path();
      for (var i = 0; i < times.length && i < s.values.length; i++) {
        final p = Offset(x(times[i]), y(s.values[i]));
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = series.length > 3 ? 1.5 : 2
          ..strokeJoin = StrokeJoin.round
          ..color = s.color,
      );
    }
    canvas.restore();
  }

  void _label(Canvas canvas, String s, Offset p, {bool right = false, bool center = false}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: GoogleFonts.ibmPlexMono(fontSize: 10.5, color: pal.ink3)),
      textDirection: TextDirection.ltr,
    )..layout();
    final double dx = right ? -tp.width : (center ? -tp.width / 2 : 0);
    tp.paint(canvas, p + Offset(dx, -tp.height / 2));
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.series != series || old.pal != pal || old.from != from || old.to != to;
}
