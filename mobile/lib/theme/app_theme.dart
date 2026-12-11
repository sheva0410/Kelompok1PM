import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

/// Huruf sama dengan web: IBM Plex Sans (isi), Plex Sans sempit (angka besar), Plex Mono (kode, jam).
class AppFonts {
  static TextStyle display({double size = 32, Color? color, FontWeight weight = FontWeight.w700}) =>
      // Plex Sans Condensed tidak ada di google_fonts 9; pakai Plex Sans variabel dengan lebar 85%.
      GoogleFonts.ibmPlexSans(fontSize: size, fontWeight: weight, color: color, height: 1, letterSpacing: -0.02 * size)
          .copyWith(fontVariations: [FontVariation.weight(weight.value.toDouble()), const FontVariation.width(85)]);

  static TextStyle mono({double size = 12, Color? color, FontWeight weight = FontWeight.w500}) =>
      GoogleFonts.ibmPlexMono(fontSize: size, fontWeight: weight, color: color);
}

ThemeData buildTheme(Brightness brightness) {
  final pal = brightness == Brightness.dark ? AppPalette.dark : AppPalette.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: pal.accent,
    brightness: brightness,
  ).copyWith(
    primary: pal.accent,
    onPrimary: pal.accentOn,
    surface: pal.sheet,
    onSurface: pal.ink,
    error: pal.danger,
    outline: pal.rule,
    outlineVariant: pal.rule2,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: brightness);
  final text = GoogleFonts.ibmPlexSansTextTheme(base.textTheme).apply(bodyColor: pal.ink, displayColor: pal.ink);
  const radius = BorderRadius.all(Radius.circular(8));

  return base.copyWith(
    scaffoldBackgroundColor: pal.paper,
    textTheme: text,
    extensions: [pal],
    dividerColor: pal.rule2,
    appBarTheme: AppBarTheme(
      backgroundColor: AppPalette.deck1,
      foregroundColor: Colors.white,
      elevation: 0,
      titleTextStyle: GoogleFonts.ibmPlexSans(fontSize: 17, fontWeight: FontWeight.w600, color: Colors.white),
    ),
    cardTheme: CardThemeData(
      color: pal.sheet,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        side: BorderSide(color: pal.rule2),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: pal.sheet,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: pal.rule)),
      enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: pal.rule)),
      focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: pal.accent, width: 2)),
      errorBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: pal.danger)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: pal.accent,
        foregroundColor: pal.accentOn,
        minimumSize: const Size(48, 48),
        shape: const RoundedRectangleBorder(borderRadius: radius),
        textStyle: GoogleFonts.ibmPlexSans(fontSize: 15.5, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: pal.ink,
        minimumSize: const Size(48, 44),
        side: BorderSide(color: pal.rule),
        shape: const RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: pal.sheet,
      indicatorColor: pal.accentSoft,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStatePropertyAll(GoogleFonts.ibmPlexSans(fontSize: 12, fontWeight: FontWeight.w500)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
