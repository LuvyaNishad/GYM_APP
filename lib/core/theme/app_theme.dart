import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_colors.dart';
import 'app_typography.dart';
import 'raised_button_surface.dart';

/// AEON global [ThemeData].
/// Pre-configured for Material 3 with the Cyber-Slate palette.
final class AppTheme {
  AppTheme._();

  static ThemeData get dark {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: AppTypography.fontBody,
      primaryColor: AppColors.primary,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: const ColorScheme.dark(
        surface: AppColors.background,
        surfaceDim: AppColors.background,
        surfaceBright: AppColors.surfaceVariant,
        surfaceContainerLowest: AppColors.background,
        surfaceContainerLow: AppColors.cardBackground,
        surfaceContainer: AppColors.surface,
        surfaceContainerHigh: AppColors.surfaceSecondary,
        surfaceContainerHighest: AppColors.surface,
        primary: AppColors.primary,
        primaryContainer: AppColors.surfaceVariant,
        onPrimaryContainer: AppColors.primary,
        secondary: AppColors.secondary,
        secondaryContainer: AppColors.surfaceSecondary,
        onSecondaryContainer: AppColors.textPrimary,
        onSecondary: AppColors.onPrimary,
        tertiary: AppColors.warning,
        onTertiary: AppColors.onPrimary,
        tertiaryContainer: AppColors.surfaceVariant,
        onTertiaryContainer: AppColors.warning,
        outline: AppColors.textMuted,
        outlineVariant: AppColors.subtleBorder,
        surfaceTint: AppColors.primary,
        error: AppColors.danger,
        onError: AppColors.onPrimary,
        onPrimary: AppColors.onPrimary,
        onSurface: AppColors.textPrimary,
        onSurfaceVariant: AppColors.textSecondary,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: AppColors.primary,
        selectionColor: AppColors.primary.withValues(alpha: 0.3),
        selectionHandleColor: AppColors.primary,
      ),

      // ── Typography ────────────────────────────────────────────────────────
      textTheme: const TextTheme(
        displayLarge: AppTypography.displayLarge,
        displayMedium: AppTypography.displayMedium,
        displaySmall: AppTypography.displayMedium,
        headlineLarge: AppTypography.headlineLarge,
        headlineMedium: AppTypography.headlineMedium,
        headlineSmall: AppTypography.headlineSmall,
        titleLarge: AppTypography.titleLarge,
        titleMedium: AppTypography.button,
        titleSmall: AppTypography.bodyMedium,
        bodyLarge: AppTypography.bodyLarge,
        bodyMedium: AppTypography.bodyMedium,
        bodySmall: AppTypography.bodySmall,
        labelLarge: AppTypography.button,
        labelMedium: AppTypography.bodySmall,
        labelSmall: AppTypography.labelSmall,
      ),

      disabledColor: AppColors.textMuted,
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: withRaisedButtonSurface(
          ElevatedButton.styleFrom(
            disabledForegroundColor: AppColors.textMuted,
            disabledBackgroundColor: AppColors.surfaceVariant,
            textStyle: AppTypography.button,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: withRaisedButtonSurface(
          FilledButton.styleFrom(
            disabledForegroundColor: AppColors.textMuted,
            disabledBackgroundColor: AppColors.surfaceVariant,
            textStyle: AppTypography.button,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          disabledForegroundColor: AppColors.textMuted,
          textStyle: AppTypography.button,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          disabledForegroundColor: AppColors.textMuted,
          textStyle: AppTypography.button,
        ),
      ),

      // ── AppBar ────────────────────────────────────────────────────────────
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: AppTypography.headlineMedium,
        iconTheme: IconThemeData(color: AppColors.textPrimary),
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
        ),
      ),

      // ── Card ──────────────────────────────────────────────────────────────
      cardTheme: CardThemeData(
        color: AppColors.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.steel, width: 1.0),
        ),
      ),

      // ── Bottom Nav ────────────────────────────────────────────────────────
      // Intentionally unthemed: AEON's bottom navigation is the custom
      // floating GlassNavPill, not a Material BottomNavigationBar.

      // ── Input ─────────────────────────────────────────────────────────────
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.steel),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.steel),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
        hintStyle: AppTypography.bodyMedium,
        labelStyle: AppTypography.bodyMedium,
      ),

      // ── Divider ───────────────────────────────────────────────────────────
      dividerTheme: const DividerThemeData(
        color: AppColors.steel,
        thickness: 0.5,
      ),
    );
  }
}
