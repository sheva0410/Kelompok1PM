import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Logo SMART-TPS: titik pemantau dengan gelombang bau (salinan LOGO di web/frontend/js/ui.js).
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 30});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(dimension: size, child: CustomPaint(painter: _LogoPainter()));
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 32);
    const box = Rect.fromLTWH(0, 0, 32, 32);
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(8)),
      Paint()..shader = const LinearGradient(colors: [Color(0xFF5B8DFF), Color(0xFF2246B8)], begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(box),
    );
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = Colors.white;
    canvas.drawArc(Rect.fromCircle(center: const Offset(16, 13.5), radius: 7), math.pi, math.pi, false, line..color = Colors.white.withValues(alpha: .55));
    canvas.drawArc(Rect.fromCircle(center: const Offset(16, 14), radius: 4), math.pi, math.pi, false, line..color = Colors.white);
    canvas.drawCircle(const Offset(16, 16), 2.4, Paint()..color = const Color(0xFFFFD15C));
    canvas.drawLine(const Offset(16, 18.5), const Offset(16, 25), line);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Logo dan nama aplikasi untuk header.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key});

  @override
  Widget build(BuildContext context) => const Row(mainAxisSize: MainAxisSize.min, children: [
        BrandLogo(size: 28),
        SizedBox(width: 10),
        Text('SMART-TPS', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16, letterSpacing: .3)),
      ]);
}
