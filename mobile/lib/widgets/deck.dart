import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Pita gelap bergaris kisi di bagian atas halaman (.deck di web).
class Deck extends StatelessWidget {
  const Deck({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 24)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppPalette.deck1, AppPalette.deck2],
        ),
        border: Border(bottom: BorderSide(color: AppPalette.deckLine)),
      ),
      child: CustomPaint(
        painter: _DeckGlow(),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class _DeckGlow extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    // Cahaya biru di kanan atas dan hijau di kiri bawah
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.6, -1.2),
          radius: 1.1,
          colors: [const Color(0x524078E6), const Color(0x004078E6)],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-1, 1.2),
          radius: 0.9,
          colors: [const Color(0x2428AA8C), const Color(0x0028AA8C)],
        ).createShader(rect),
    );
    // Garis kisi 48 px yang memudar ke bawah
    const step = 48.0;
    for (var x = 0.0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), _fade(size));
    }
    for (var y = 0.0; y < size.height; y += step) {
      final fade = 0.9 - 0.75 * (y / size.height);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), Paint()..color = AppPalette.deckLine.withValues(alpha: AppPalette.deckLine.a * fade));
    }
  }

  Paint _fade(Size size) => Paint()
    ..shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [AppPalette.deckLine.withValues(alpha: AppPalette.deckLine.a * .9), AppPalette.deckLine.withValues(alpha: AppPalette.deckLine.a * .15)],
    ).createShader(Offset.zero & size);

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
