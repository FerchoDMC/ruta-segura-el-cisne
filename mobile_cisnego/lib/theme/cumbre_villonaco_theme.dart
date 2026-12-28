import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Tokens semánticos oficiales de la paleta "Cumbre Villonaco" (WCAG 2.1 medido).
/// - Modo Día: piedra cálida + verde bosque vivo (contraste 17.45:1 AAA en tinta).
/// - Modo Madrugada (5:00 AM): oscuro calibrado con menor croma para no encandilar.
@immutable
class CumbreColors extends ThemeExtension<CumbreColors> {
  const CumbreColors({
    required this.bgCanvas,
    required this.bgSurface,
    required this.bgSubtle,
    required this.borderDefault,
    required this.textPrimary,
    required this.textSecondary,
    required this.accentSolid,
    required this.accentOnSolid,
    required this.accentTint,
    required this.accentTintText,
    required this.waterSolid,
    required this.waterTint,
    required this.waterTintText,
    required this.warnSolid,
    required this.warnTint,
    required this.sosSolid,
    required this.sosOnSolid,
    required this.sosTint,
  });

  final Color bgCanvas;
  final Color bgSurface;
  final Color bgSubtle;
  final Color borderDefault;
  final Color textPrimary;
  final Color textSecondary;
  final Color accentSolid;
  final Color accentOnSolid;
  final Color accentTint;
  final Color accentTintText;
  final Color waterSolid;
  final Color waterTint;
  final Color waterTintText;
  final Color warnSolid;
  final Color warnTint;
  final Color sosSolid;
  final Color sosOnSolid;
  final Color sosTint;

  static const CumbreColors day = CumbreColors(
    bgCanvas: Color(0xFFF6F5F0),
    bgSurface: Color(0xFFFFFFFF),
    bgSubtle: Color(0xFFECEAE1),
    borderDefault: Color(0xFFD6D3C8),
    textPrimary: Color(0xFF161B17),
    textSecondary: Color(0xFF4A544C),
    accentSolid: Color(0xFF1F5E3B),
    accentOnSolid: Color(0xFFFFFFFF),
    accentTint: Color(0xFFE3F1E8),
    accentTintText: Color(0xFF144229),
    waterSolid: Color(0xFF0E7490),
    waterTint: Color(0xFFE0F2F7),
    waterTintText: Color(0xFF0C5A70),
    warnSolid: Color(0xFF9A4C07),
    warnTint: Color(0xFFFEF3C7),
    sosSolid: Color(0xFFB91C1C),
    sosOnSolid: Color(0xFFFFFFFF),
    sosTint: Color(0xFFFEE2E2),
  );

  static const CumbreColors dawn = CumbreColors(
    bgCanvas: Color(0xFF111613),
    bgSurface: Color(0xFF19201C),
    bgSubtle: Color(0xFF222C26),
    borderDefault: Color(0xFF2F3D35),
    textPrimary: Color(0xFFF1F3F1),
    textSecondary: Color(0xFFA7B5AC),
    accentSolid: Color(0xFF3FA36C),
    accentOnSolid: Color(0xFF09170F),
    accentTint: Color(0xFF1A3326),
    accentTintText: Color(0xFF9CE0B8),
    waterSolid: Color(0xFF38BDF8),
    waterTint: Color(0xFF122B38),
    waterTintText: Color(0xFF8CE0FC),
    warnSolid: Color(0xFFF59E0B),
    warnTint: Color(0xFF33240C),
    sosSolid: Color(0xFFEF4444),
    sosOnSolid: Color(0xFFFFFFFF),
    sosTint: Color(0xFF381515),
  );

  @override
  CumbreColors copyWith({
    Color? bgCanvas,
    Color? bgSurface,
    Color? bgSubtle,
    Color? borderDefault,
    Color? textPrimary,
    Color? textSecondary,
    Color? accentSolid,
    Color? accentOnSolid,
    Color? accentTint,
    Color? accentTintText,
    Color? waterSolid,
    Color? waterTint,
    Color? waterTintText,
    Color? warnSolid,
    Color? warnTint,
    Color? sosSolid,
    Color? sosOnSolid,
    Color? sosTint,
  }) {
    return CumbreColors(
      bgCanvas: bgCanvas ?? this.bgCanvas,
      bgSurface: bgSurface ?? this.bgSurface,
      bgSubtle: bgSubtle ?? this.bgSubtle,
      borderDefault: borderDefault ?? this.borderDefault,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      accentSolid: accentSolid ?? this.accentSolid,
      accentOnSolid: accentOnSolid ?? this.accentOnSolid,
      accentTint: accentTint ?? this.accentTint,
      accentTintText: accentTintText ?? this.accentTintText,
      waterSolid: waterSolid ?? this.waterSolid,
      waterTint: waterTint ?? this.waterTint,
      waterTintText: waterTintText ?? this.waterTintText,
      warnSolid: warnSolid ?? this.warnSolid,
      warnTint: warnTint ?? this.warnTint,
      sosSolid: sosSolid ?? this.sosSolid,
      sosOnSolid: sosOnSolid ?? this.sosOnSolid,
      sosTint: sosTint ?? this.sosTint,
    );
  }

  @override
  CumbreColors lerp(ThemeExtension<CumbreColors>? other, double t) {
    if (other is! CumbreColors) return this;
    return CumbreColors(
      bgCanvas: Color.lerp(bgCanvas, other.bgCanvas, t)!,
      bgSurface: Color.lerp(bgSurface, other.bgSurface, t)!,
      bgSubtle: Color.lerp(bgSubtle, other.bgSubtle, t)!,
      borderDefault: Color.lerp(borderDefault, other.borderDefault, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      accentSolid: Color.lerp(accentSolid, other.accentSolid, t)!,
      accentOnSolid: Color.lerp(accentOnSolid, other.accentOnSolid, t)!,
      accentTint: Color.lerp(accentTint, other.accentTint, t)!,
      accentTintText: Color.lerp(accentTintText, other.accentTintText, t)!,
      waterSolid: Color.lerp(waterSolid, other.waterSolid, t)!,
      waterTint: Color.lerp(waterTint, other.waterTint, t)!,
      waterTintText: Color.lerp(waterTintText, other.waterTintText, t)!,
      warnSolid: Color.lerp(warnSolid, other.warnSolid, t)!,
      warnTint: Color.lerp(warnTint, other.warnTint, t)!,
      sosSolid: Color.lerp(sosSolid, other.sosSolid, t)!,
      sosOnSolid: Color.lerp(sosOnSolid, other.sosOnSolid, t)!,
      sosTint: Color.lerp(sosTint, other.sosTint, t)!,
    );
  }
}

class CumbreVillonacoTheme {
  CumbreVillonacoTheme._();

  static ThemeData build({
    required bool isDark,
    required bool seniorMode,
  }) {
    final c = isDark ? CumbreColors.dawn : CumbreColors.day;
    final baseTextTheme = GoogleFonts.interTextTheme(
      isDark ? ThemeData.dark().textTheme : ThemeData.light().textTheme,
    ).apply(
      bodyColor: c.textPrimary,
      displayColor: c.textPrimary,
    );

    final borderWidth = seniorMode ? 2.0 : 1.0;
    final minButtonHeight = seniorMode ? 56.0 : 48.0;

    return ThemeData(
      useMaterial3: true,
      brightness: isDark ? Brightness.dark : Brightness.light,
      scaffoldBackgroundColor: c.bgCanvas,
      colorScheme: ColorScheme(
        brightness: isDark ? Brightness.dark : Brightness.light,
        primary: c.accentSolid,
        onPrimary: c.accentOnSolid,
        secondary: c.waterSolid,
        onSecondary: Colors.white,
        error: c.sosSolid,
        onError: c.sosOnSolid,
        surface: c.bgSurface,
        onSurface: c.textPrimary,
        outline: c.borderDefault,
      ),
      textTheme: baseTextTheme.copyWith(
        headlineSmall: baseTextTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
        titleLarge: baseTextTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleMedium: baseTextTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
        bodyMedium: baseTextTheme.bodyMedium?.copyWith(
          height: 1.45,
        ),
      ),
      cardTheme: CardThemeData(
        color: c.bgSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: c.borderDefault, width: borderWidth),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.accentSolid,
          foregroundColor: c.accentOnSolid,
          minimumSize: Size(0, minButtonHeight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: GoogleFonts.inter(
            fontWeight: FontWeight.w600,
            fontSize: seniorMode ? 17 : 15,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.textPrimary,
          backgroundColor: c.bgSubtle,
          minimumSize: Size(0, minButtonHeight),
          side: BorderSide(color: c.borderDefault, width: borderWidth),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: GoogleFonts.inter(
            fontWeight: FontWeight.w600,
            fontSize: seniorMode ? 16 : 14,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.bgSurface,
        indicatorColor: c.accentTint,
        elevation: 0,
        height: seniorMode ? 76 : 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return GoogleFonts.inter(
            fontSize: seniorMode ? 13 : 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? c.accentSolid : c.textSecondary,
          );
        }),
      ),
      extensions: [c],
    );
  }
}

extension CumbreThemeContext on BuildContext {
  CumbreColors get cumbre =>
      Theme.of(this).extension<CumbreColors>() ?? CumbreColors.day;
}
