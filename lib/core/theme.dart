import 'package:flutter/material.dart';

// PRESENTATION - shared colours and sizes. Same look as the iOS app: grey background, white cards, blue accent.
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.card,
    required this.border,
    required this.secondaryText,
    required this.success,
    required this.danger,
    required this.warning,
    required this.videoBase,
  });

  final Color card;
  final Color border;
  final Color secondaryText;
  final Color success;
  final Color danger;
  final Color warning;
  final Color videoBase;

  static const light = AppColors(
    card: Colors.white,
    border: Color(0x33000000),
    secondaryText: Color(0x993C3C43),
    success: Color(0xFF34C759),
    danger: Color(0xFFFF3B30),
    warning: Color(0xFFFF9500),
    videoBase: Color(0xFF212121),
  );

  static const dark = AppColors(
    card: Color(0xFF1C1C1E),
    border: Color(0x59545458),
    secondaryText: Color(0x99EBEBF5),
    success: Color(0xFF30D158),
    danger: Color(0xFFFF453A),
    warning: Color(0xFFFF9F0A),
    videoBase: Color(0xFF212121),
  );

  @override
  AppColors copyWith({Color? card}) => this;

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) => this;
}

extension ThemeContext on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
  Color get accent => Theme.of(this).colorScheme.primary;
}

class AppTheme {
  static const double radius = 12;
  static const double screenPadding = 16;

  static ThemeData light() => _build(Brightness.light, const Color(0xFFF2F2F7), const Color(0xFF007AFF), AppColors.light);
  static ThemeData dark() => _build(Brightness.dark, Colors.black, const Color(0xFF0A84FF), AppColors.dark);

  static ThemeData _build(Brightness brightness, Color background, Color accent, AppColors colors) {
    final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: brightness).copyWith(
      primary: accent,
      surface: colors.card,
      error: colors.danger,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      extensions: [colors],
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: brightness == Brightness.dark ? Colors.white : Colors.black,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.card,
        indicatorColor: accent.withValues(alpha: 0.15),
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.all(const TextStyle(fontSize: 11, fontWeight: FontWeight.w500)),
      ),
      dividerColor: colors.border,
      inputDecorationTheme: const InputDecorationTheme(border: InputBorder.none, isDense: true),
    );
  }
}
