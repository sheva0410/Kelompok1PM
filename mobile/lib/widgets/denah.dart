import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

import '../data/models.dart';
import '../theme/app_colors.dart';

/// Denah TPS 2D (26 × 15 m), salinan denah SVG di web/frontend/js/ui.js.
/// Koordinat gambar memakai kotak 640 × 430 seperti viewBox SVG di web,
/// lalu diskalakan ke lebar layar. 1 m = 20 satuan.
class Denah extends StatefulWidget {
  const Denah({super.key, required this.nodes, this.onNodeTap, this.selected, this.onMove});

  final List<NodeStatus> nodes;
  final ValueChanged<NodeStatus>? onNodeTap;
  final String? selected;

  /// Diisi = mode ubah posisi: penanda bisa digeser, posisi dibulatkan ke 0,5 m
  /// dan dibatasi 0,5 m dari pagar (enableDrag di web). Label di bawah penanda berisi koordinat.
  final void Function(String id, double x, double y)? onMove;

  @override
  State<Denah> createState() => _DenahState();
}

class _DenahState extends State<Denah> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  bool get _hasHigh => widget.nodes.any((n) => n.active && n.level == 2);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse();
  }

  @override
  void didUpdateWidget(Denah old) {
    super.didUpdateWidget(old);
    _syncPulse();
  }

  // Denyut hanya berjalan bila ada node Tinggi dan pengguna tidak memilih "kurangi animasi".
  void _syncPulse() {
    final reduce = MediaQuery.of(context).disableAnimations;
    if (_hasHigh && !reduce) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else {
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  String? _dragging;

  NodeStatus? _hit(Offset local, Size size) {
    final p = local / (size.width / _DenahPainter.w);
    NodeStatus? best;
    var bestD = 36.0;
    for (final n in widget.nodes) {
      final d = (p - _DenahPainter.at(n)).distance;
      if (d <= bestD) {
        best = n;
        bestD = d;
      }
    }
    return best;
  }

  void _drag(Offset local, Size size) {
    final id = _dragging;
    if (id == null) return;
    final p = local / (size.width / _DenahPainter.w);
    double snap(double v, double lo, double hi) => (v.clamp(lo, hi) * 2).round() / 2;
    widget.onMove!(id, snap((p.dx - 50) / 20, 0.5, 25.5), snap((p.dy - 50) / 20, 0.5, 14.5));
  }

  void _tap(TapUpDetails d, Size size) {
    final s = size.width / _DenahPainter.w;
    final p = d.localPosition / s;
    for (final n in widget.nodes) {
      if ((p - _DenahPainter.at(n)).distance <= 36) {
        widget.onNodeTap?.call(n);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Semantics(
      label: 'Denah TPS dengan ${widget.nodes.length} node. ${widget.nodes.map((n) => '${n.id} ${n.levelName}').join(', ')}',
      child: AspectRatio(
        aspectRatio: _DenahPainter.w / _DenahPainter.h,
        child: LayoutBuilder(builder: (context, box) {
          final edit = widget.onMove != null;
          return GestureDetector(
            onTapUp: widget.onNodeTap == null || edit ? null : (d) => _tap(d, box.biggest),
            onPanStart: edit ? (d) => setState(() => _dragging = _hit(d.localPosition, box.biggest)?.id) : null,
            onPanUpdate: edit ? (d) => _drag(d.localPosition, box.biggest) : null,
            onPanEnd: edit ? (_) => setState(() => _dragging = null) : null,
            child: CustomPaint(
              painter: _DenahPainter(nodes: widget.nodes, pal: pal, pulse: _pulse, selected: _dragging ?? widget.selected, edit: edit),
              size: box.biggest,
            ),
          );
        }),
      ),
    );
  }
}

class _DenahPainter extends CustomPainter {
  _DenahPainter({required this.nodes, required this.pal, required this.pulse, this.selected, this.edit = false}) : super(repaint: pulse);

  static const w = 640.0, h = 430.0;
  static Offset at(NodeStatus n) => Offset(50 + n.x * 20, 50 + n.y * 20);

  final List<NodeStatus> nodes;
  final AppPalette pal;
  final Animation<double> pulse;
  final String? selected;
  final bool edit;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / w);
    final stroke = Paint()..style = PaintingStyle.stroke;

    canvas.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = pal.sheet);

    // Kisi 1 m dan 5 m di dalam pagar
    for (var i = 0; i <= 26; i++) {
      final x = 50.0 + i * 20;
      canvas.drawLine(Offset(x, 50), Offset(x, 350), stroke..color = i % 5 == 0 ? pal.gridMajor : pal.grid..strokeWidth = 1);
    }
    for (var j = 0; j <= 15; j++) {
      final y = 50.0 + j * 20;
      canvas.drawLine(Offset(50, y), Offset(570, y), stroke..color = j % 5 == 0 ? pal.gridMajor : pal.grid..strokeWidth = 1);
    }

    // Pagar dengan celah gerbang di sisi selatan
    final fence = Path()
      ..moveTo(290, 350)
      ..lineTo(50, 350)
      ..lineTo(50, 50)
      ..lineTo(570, 50)
      ..lineTo(570, 350)
      ..lineTo(370, 350);
    canvas.drawPath(fence, stroke..color = pal.ink..strokeWidth = 2);
    _dashed(canvas, Path()..addArc(Rect.fromCircle(center: const Offset(370, 350), radius: 80), math.pi, math.pi / 3), pal.ink3, 1, 3, 3);
    _text(canvas, 'GERBANG', const Offset(330, 370), pal.ink3);

    // Jalan akses
    canvas.drawRect(const Rect.fromLTWH(0, 374, w, 26), Paint()..color = pal.rule2);
    _dashed(canvas, Path()..moveTo(0, 387)..lineTo(w, 387), pal.ink3.withValues(alpha: .6), 1, 14, 10);
    _text(canvas, 'JALAN AKSES TERMINAL', const Offset(150, 391), pal.ink3, size: 10);

    // Ukuran 26 m dan 15 m
    canvas.drawPath(Path()..moveTo(50, 30)..lineTo(570, 30)..moveTo(50, 24)..lineTo(50, 36)..moveTo(570, 24)..lineTo(570, 36), stroke..color = pal.ink3..strokeWidth = 1);
    canvas.drawRect(const Rect.fromLTWH(290, 21, 60, 18), Paint()..color = pal.sheet);
    _text(canvas, '26 m', const Offset(320, 34), pal.ink3);
    canvas.drawPath(Path()..moveTo(28, 50)..lineTo(28, 350)..moveTo(22, 50)..lineTo(34, 50)..moveTo(22, 350)..lineTo(34, 350), stroke);
    canvas.drawRect(const Rect.fromLTWH(19, 176, 18, 48), Paint()..color = pal.sheet);
    _text(canvas, '15 m', const Offset(28, 200), pal.ink3, rotate: true);

    // Arah utara
    canvas.drawPath(Path()..moveTo(605, 60)..lineTo(613, 86)..lineTo(605, 81)..lineTo(597, 86)..close(), Paint()..color = pal.ink);
    _text(canvas, 'U', const Offset(605, 102), pal.ink, bold: true);

    // Pos jaga, bak kontainer, timbunan sampah, saluran
    canvas.drawRect(const Rect.fromLTWH(70, 70, 50, 30), Paint()..color = pal.rule2);
    canvas.drawRect(const Rect.fromLTWH(70, 70, 50, 30), stroke..color = pal.ink2..strokeWidth = 1);
    _text(canvas, 'POS', const Offset(95, 89), pal.ink3);

    const bak = Rect.fromLTWH(410, 80, 100, 60);
    canvas.drawRect(bak, Paint()..color = pal.sheet);
    canvas.drawLine(bak.topLeft, bak.bottomRight, stroke..color = pal.rule..strokeWidth = 1);
    canvas.drawLine(bak.topRight, bak.bottomLeft, stroke);
    canvas.drawRect(bak, stroke..color = pal.ink2..strokeWidth = 1.5);
    canvas.drawRect(const Rect.fromLTWH(418, 100, 84, 20), Paint()..color = pal.sheet);
    _text(canvas, 'BAK 6 m³', const Offset(460, 114), pal.ink, bold: true);

    final mound = Path()
      ..moveTo(210, 160)
      ..lineTo(290, 140)
      ..lineTo(360, 160)
      ..lineTo(380, 220)
      ..lineTo(340, 266)
      ..lineTo(250, 270)
      ..lineTo(200, 230)
      ..close();
    canvas.save();
    canvas.clipPath(mound);
    for (var d = -300.0; d < 300; d += 8) {
      canvas.drawLine(Offset(200 + d, 140), Offset(200 + d + 130, 270), stroke..color = pal.ink3.withValues(alpha: .55)..strokeWidth = 1);
    }
    canvas.restore();
    canvas.drawPath(mound, stroke..color = pal.ink3..strokeWidth = 1.2);
    canvas.drawRect(const Rect.fromLTWH(226, 196, 128, 20), Paint()..color = pal.sheet.withValues(alpha: .92));
    _text(canvas, 'TIMBUNAN SAMPAH', const Offset(290, 210), pal.ink, bold: true);

    _dashed(canvas, Path()..moveTo(64, 150)..lineTo(64, 330), pal.accent.withValues(alpha: .55), 2, 6, 4);
    _text(canvas, 'SALURAN', const Offset(56, 240), pal.ink3, size: 9.5, rotate: true);

    for (final n in nodes) {
      _node(canvas, n);
    }
  }

  void _node(Canvas canvas, NodeStatus n) {
    final c = at(n);
    final lc = pal.level(n.level, active: n.active);

    if (n.active && n.level == 2 && pulse.value > 0) {
      final t = pulse.value;
      canvas.drawCircle(c, 19 + 20 * t, Paint()..color = lc.base.withValues(alpha: .45 * (1 - t)));
    }
    if (selected == n.id) {
      canvas.drawCircle(c, 27, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = pal.accent);
    }
    final core = Rect.fromCircle(center: c, radius: 19);
    canvas.drawCircle(c + const Offset(0, 3), 19, Paint()..color = lc.glow..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    canvas.drawCircle(c, 19, Paint()..shader = lc.gradient.createShader(core));
    canvas.drawCircle(c, 19, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = pal.sheet);
    _text(canvas, n.id, c + const Offset(0, 5.5), lc.on, bold: true, size: 15);

    String c1(double v) => v.toStringAsFixed(1).replaceAll('.', ',');
    final tag = edit ? '${c1(n.x)} , ${c1(n.y)}' : n.levelName;
    final tp = _painter(tag, lc.on, 13, true);
    final tw = tp.width + 14;
    final r = RRect.fromRectAndRadius(Rect.fromCenter(center: c + const Offset(0, 36), width: tw, height: 22), const Radius.circular(3));
    canvas.drawRRect(r, Paint()..color = n.active ? lc.base : pal.off.b);
    tp.paint(canvas, c + Offset(-tp.width / 2, 36 - tp.height / 2));
  }

  TextPainter _painter(String s, Color color, double size, bool bold) => TextPainter(
        text: TextSpan(
          text: s,
          style: GoogleFonts.ibmPlexMono(fontSize: size, color: color, fontWeight: bold ? FontWeight.w600 : FontWeight.w500, letterSpacing: .4),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

  /// Teks rata tengah dengan garis dasar di [p], seperti text-anchor="middle" di SVG.
  void _text(Canvas canvas, String s, Offset p, Color color, {double size = 10.5, bool bold = false, bool rotate = false}) {
    final tp = _painter(s, color, size, bold);
    canvas.save();
    canvas.translate(p.dx, p.dy);
    if (rotate) {
      canvas.rotate(-math.pi / 2);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
    } else {
      tp.paint(canvas, Offset(-tp.width / 2, -tp.computeDistanceToActualBaseline(TextBaseline.alphabetic)));
    }
    canvas.restore();
  }

  void _dashed(Canvas canvas, Path path, Color color, double width, double dash, double gap) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = color;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += dash + gap) {
        canvas.drawPath(m.extractPath(d, math.min(d + dash, m.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DenahPainter old) => old.nodes != nodes || old.pal != pal || old.selected != selected || old.edit != edit;
}
