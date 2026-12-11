import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Kotak abu-abu berkedip selama data dimuat (.skel di web).
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, required this.height, this.dark = false, this.radius = 8});
  final double height;
  final bool dark;
  final double radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.dark ? Colors.white.withValues(alpha: .06) : context.pal.rule2;
    final hi = widget.dark ? Colors.white.withValues(alpha: .12) : context.pal.paper2;
    return FadeTransition(
      opacity: Tween(begin: 0.55, end: 1.0).animate(_c),
      child: Container(
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          gradient: LinearGradient(colors: [base, hi, base]),
        ),
      ),
    );
  }
}

/// Kotak "Data gagal dimuat" dengan tombol Coba lagi (.state-box di web).
class ErrorBox extends StatelessWidget {
  const ErrorBox({super.key, required this.message, required this.onRetry, this.title = 'Data gagal dimuat', this.dark = false});
  final String title;
  final String message;
  final VoidCallback onRetry;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final fg = dark ? Colors.white : pal.ink;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: dark ? AppPalette.deckGlass : pal.sheet,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? AppPalette.deckLine : pal.rule),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: fg)),
        const SizedBox(height: 6),
        Text(message, style: TextStyle(color: dark ? AppPalette.deckInk2 : pal.ink2)),
        const SizedBox(height: 14),
        FilledButton(onPressed: onRetry, child: const Text('Coba lagi')),
      ]),
    );
  }
}

/// Teks kosong untuk daftar tanpa isi.
class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(child: Text(text, style: TextStyle(color: context.pal.ink3))),
      );
}
