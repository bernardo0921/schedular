import 'package:material_ui/material_ui.dart';

/// Application Material 3 themes and color/priority helpers.
abstract final class AppTheme {
  static const Color _seedColor = Color(0xFF2563EB);

  static ThemeData get lightTheme => _buildTheme(Brightness.light);

  static ThemeData get darkTheme => _buildTheme(Brightness.dark);

  static ThemeData _buildTheme(Brightness brightness) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: _seedColor,
      brightness: brightness,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 1,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        indicatorColor: colorScheme.secondaryContainer,
      ),
    );
  }

  /// Returns a semantic color for a task priority (`0 = low`, `1 = med`, `2 = high`).
  static Color priorityColor(int priority, ColorScheme colorScheme) {
    return switch (priority) {
      2 => colorScheme.error,
      1 => const Color(0xFFF59E0B),
      _ => colorScheme.outline,
    };
  }

  /// Returns a human-readable label for a task priority (`0 = low`, `1 = med`, `2 = high`).
  static String priorityLabel(int priority) {
    return switch (priority) {
      2 => 'High',
      1 => 'Medium',
      _ => 'Low',
    };
  }

  /// Converts a stored ARGB integer [colorHex] to a [Color], with a fallback.
  static Color categoryColor(int? colorHex, {Color fallback = _seedColor}) {
    if (colorHex == null) return fallback;
    return Color(colorHex);
  }

  /// Computes a readable foreground color (black or white) for a category chip.
  static Color categoryForegroundColor(Color background) {
    return ThemeData.estimateBrightnessForColor(background) == Brightness.dark
        ? Colors.white
        : Colors.black87;
  }
}
