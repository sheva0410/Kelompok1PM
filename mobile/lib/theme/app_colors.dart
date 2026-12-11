import 'package:material_ui/material_ui.dart';

/// Warna satu tingkat bau. Nilainya disalin dari token di
/// web/frontend/css/style.css (--lv0-*, --lv1-*, --lv2-*, --off-*).
@immutable
class LevelColors {
  const LevelColors({
    required this.base,
    required this.on,
    required this.soft,
    required this.ink,
    required this.a,
    required this.b,
    required this.glow,
  });

  /// Warna utama (titik, garis).
  final Color base;

  /// Warna teks di atas gradien [a] ke [b].
  final Color on;

  /// Latar lembut, misalnya untuk pill.
  final Color soft;

  /// Warna teks di atas [soft].
  final Color ink;
  final Color a;
  final Color b;
  final Color glow;

  LinearGradient get gradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [a, b],
      );
}

/// Semua warna aplikasi, versi terang dan gelap, sama dengan web.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.paper,
    required this.paper2,
    required this.sheet,
    required this.ink,
    required this.ink2,
    required this.ink3,
    required this.rule,
    required this.rule2,
    required this.grid,
    required this.gridMajor,
    required this.accent,
    required this.accent2,
    required this.accentOn,
    required this.accentSoft,
    required this.danger,
    required this.lv0,
    required this.lv1,
    required this.lv2,
    required this.off,
  });

  final Color paper, paper2, sheet;
  final Color ink, ink2, ink3;
  final Color rule, rule2, grid, gridMajor;
  final Color accent, accent2, accentOn, accentSoft, danger;
  final LevelColors lv0, lv1, lv2, off;

  // Pita gelap di bagian atas halaman (.deck di web). Sama untuk tema terang dan gelap.
  static const deck1 = Color(0xFF0A1424);
  static const deck2 = Color(0xFF122540);
  static const deck3 = Color(0xFF1A3152);
  static const deckLine = Color(0x2496B4E6);
  static const deckInk = Color(0xFFEAF0FA);
  static const deckInk2 = Color(0xFFA4B4CC);
  static const deckInk3 = Color(0xFF7487A3);
  static const deckGlass = Color(0x0BFFFFFF);

  /// Warna untuk tingkat bau. `null` atau node tidak aktif memakai warna abu-abu.
  LevelColors level(int? lv, {bool active = true}) {
    if (!active || lv == null) return off;
    return [lv0, lv1, lv2][lv];
  }

  static const light = AppPalette(
    paper: Color(0xFFEDF1F6),
    paper2: Color(0xFFE4EAF2),
    sheet: Color(0xFFFFFFFF),
    ink: Color(0xFF101B2D),
    ink2: Color(0xFF46546A),
    ink3: Color(0xFF74829A),
    rule: Color(0xFFD3DBE6),
    rule2: Color(0xFFE6EBF2),
    grid: Color(0xFFEAEFF5),
    gridMajor: Color(0xFFD6DEE8),
    accent: Color(0xFF2E67F8),
    accent2: Color(0xFF1E4FD6),
    accentOn: Color(0xFFFFFFFF),
    accentSoft: Color(0xFFE3EBFF),
    danger: Color(0xFFC62F28),
    lv0: LevelColors(
      base: Color(0xFF1E9A55),
      on: Color(0xFFFFFFFF),
      soft: Color(0xFFDDF4E7),
      ink: Color(0xFF11643A),
      a: Color(0xFF34D17A),
      b: Color(0xFF138449),
      glow: Color(0x6134D17A),
    ),
    lv1: LevelColors(
      base: Color(0xFFE5A300),
      on: Color(0xFF2A1C00),
      soft: Color(0xFFFFF1C9),
      ink: Color(0xFF714F00),
      a: Color(0xFFFFD15C),
      b: Color(0xFFE89A00),
      glow: Color(0x61FFC233),
    ),
    lv2: LevelColors(
      base: Color(0xFFD93A32),
      on: Color(0xFFFFFFFF),
      soft: Color(0xFFFDE2DF),
      ink: Color(0xFF8E1F19),
      a: Color(0xFFFF6E60),
      b: Color(0xFFC92A24),
      glow: Color(0x73FF5A4E),
    ),
    off: LevelColors(
      base: Color(0xFF8A95A5),
      on: Color(0xFFFFFFFF),
      soft: Color(0xFFE5E9EF),
      ink: Color(0xFF4D586A),
      a: Color(0xFF8A95A5),
      b: Color(0xFF677284),
      glow: Color(0x338A95A5),
    ),
  );

  static const dark = AppPalette(
    paper: Color(0xFF0C121B),
    paper2: Color(0xFF111926),
    sheet: Color(0xFF151E2B),
    ink: Color(0xFFE7EDF6),
    ink2: Color(0xFFA7B4C7),
    ink3: Color(0xFF7D8BA1),
    rule: Color(0xFF263244),
    rule2: Color(0xFF1E2837),
    grid: Color(0xFF18212E),
    gridMajor: Color(0xFF232F40),
    accent: Color(0xFF7EA6FF),
    accent2: Color(0xFF5E8BFA),
    accentOn: Color(0xFF0A1424),
    accentSoft: Color(0xFF1A2742),
    danger: Color(0xFFFF8A82),
    lv0: LevelColors(
      base: Color(0xFF3CCB7C),
      on: Color(0xFFFFFFFF),
      soft: Color(0xFF11291C),
      ink: Color(0xFF9FE6BE),
      a: Color(0xFF34D17A),
      b: Color(0xFF138449),
      glow: Color(0x6134D17A),
    ),
    lv1: LevelColors(
      base: Color(0xFFF2BC3A),
      on: Color(0xFF2A1C00),
      soft: Color(0xFF2E2510),
      ink: Color(0xFFF7DB92),
      a: Color(0xFFFFD15C),
      b: Color(0xFFE89A00),
      glow: Color(0x61FFC233),
    ),
    lv2: LevelColors(
      base: Color(0xFFFF6A5F),
      on: Color(0xFFFFFFFF),
      soft: Color(0xFF351719),
      ink: Color(0xFFFFB5AE),
      a: Color(0xFFFF6E60),
      b: Color(0xFFC92A24),
      glow: Color(0x73FF5A4E),
    ),
    off: LevelColors(
      base: Color(0xFF6F7B8C),
      on: Color(0xFFFFFFFF),
      soft: Color(0xFF1D2633),
      ink: Color(0xFFA7B4C7),
      a: Color(0xFF8A95A5),
      b: Color(0xFF677284),
      glow: Color(0x338A95A5),
    ),
  );

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(AppPalette? other, double t) => t < 0.5 || other == null ? this : other;
}

extension PaletteContext on BuildContext {
  AppPalette get pal => Theme.of(this).extension<AppPalette>()!;
}
