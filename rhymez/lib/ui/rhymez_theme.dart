import 'package:flutter/material.dart';

abstract final class RhymezTheme {
  static const pink = Color(0xFFFF2D55);
  static const background = Color(0xFF0C0C10);
  static const surface = Color(0xFF1C1C24);
  static const muted = Color(0xFFA4A3AF);

  static ThemeData get dark {
    final base = ThemeData.dark(useMaterial3: true);
    final scheme = ColorScheme.fromSeed(
      seedColor: pink,
      brightness: Brightness.dark,
      surface: background,
      primary: pink,
      onPrimary: Colors.white,
    );
    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      textTheme: base.textTheme.apply(
        bodyColor: const Color(0xFFF5F3F7),
        displayColor: const Color(0xFFF5F3F7),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: base.textTheme.titleLarge!.copyWith(
          fontSize: 23,
          fontWeight: FontWeight.w700,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        hintStyle: const TextStyle(color: muted),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: background,
        indicatorColor: pink.withValues(alpha: 0.12),
        height: 70,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: states.contains(WidgetState.selected) ? pink : muted,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? pink : muted,
            size: 25,
          ),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        showDragHandle: true,
        modalBackgroundColor: surface,
      ),
      sliderTheme: base.sliderTheme.copyWith(
        activeTrackColor: pink,
        inactiveTrackColor: const Color(0xFF51434D),
        thumbColor: pink,
        trackHeight: 3,
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0xFF292932),
        thickness: 0.5,
      ),
    );
  }
}
