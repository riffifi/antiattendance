import 'package:antiattendance/frontend/typography.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum AppThemeMode { light, dark, amoled }

abstract final class AppColors {
  static const paper = Colors.white;
  static const ink = Color(0xFF111111);
  static const muted = Color(0xFF6C6C6C);
  static const blue = Color(0xFF244BD8);
  static const deepBlue = Color(0xFF244BD8);
  static const line = Color(0xFFC9C9C9);
  static const lime = Color(0xFFD9F36B);
  static const mint = Color(0xFFE7F6EE);
  static const red = Color(0xFFFCE9E4);
}

class AppPalette {
  const AppPalette({
    required this.paper,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.blue,
    required this.onBlue,
    required this.deepBlue,
    required this.line,
    required this.selected,
    required this.mint,
    required this.success,
  });

  final Color paper;
  final Color surface;
  final Color ink;
  final Color muted;
  final Color blue;
  final Color onBlue;
  final Color deepBlue;
  final Color line;
  final Color selected;
  final Color mint;
  final Color success;

  Color get selectionSurface =>
      Color.alphaBlend(selected.withValues(alpha: .28), surface);

  static AppPalette of(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return AppPalette(
      paper: theme.scaffoldBackgroundColor,
      surface: scheme.surface,
      ink: scheme.onSurface,
      muted: scheme.onSurfaceVariant,
      blue: scheme.primary,
      onBlue: scheme.onPrimary,
      deepBlue: isDark ? scheme.onPrimaryContainer : scheme.primary,
      line: scheme.outlineVariant,
      selected: scheme.primaryContainer,
      mint: scheme.secondaryContainer,
      success: isDark ? const Color(0xFF73D5AB) : const Color(0xFF238664),
    );
  }
}

extension AppPaletteContext on BuildContext {
  AppPalette get palette => AppPalette.of(this);
}

abstract final class AppTheme {
  static ThemeData get light => build(AppThemeMode.light);

  static final _cache = <(AppThemeMode, TargetPlatform), ThemeData>{};

  static ThemeData build(AppThemeMode mode, {Color? systemAccent}) =>
      systemAccent != null
      ? _build(mode, systemAccent)
      : _cache.putIfAbsent((mode, defaultTargetPlatform), () => _build(mode));

  static ThemeData _build(AppThemeMode mode, [Color? systemAccent]) {
    final brightness = mode == AppThemeMode.light
        ? Brightness.light
        : Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: systemAccent ?? const Color(0xff455be0),
      brightness: brightness,
    );
    final colors = mode == AppThemeMode.amoled
        ? scheme.copyWith(
            surface: Colors.black,
            surfaceContainerLowest: Colors.black,
          )
        : scheme;
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      fontFamily: 'Geist',
    );
    return base.copyWith(
      colorScheme: colors,
      scaffoldBackgroundColor: colors.surface,
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? colors.surfaceContainerLow
              : colors.surfaceContainerHigh,
        ),
        hintStyle: TextStyle(color: colors.onSurfaceVariant),
        errorStyle: TextStyle(color: colors.error),
        prefixIconColor: colors.onSurfaceVariant,
        suffixIconColor: colors.onSurfaceVariant,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: colors.primary, width: 2),
        ),
      ),
      textTheme: base.textTheme.copyWith(
        headlineLarge: AaType.title.style(color: colors.onSurface),
        headlineMedium: AaType.heading.style(color: colors.onSurface),
        headlineSmall: AaType.heading.style(color: colors.onSurface),
        titleLarge: AaType.heading.style(color: colors.onSurface),
        titleMedium: AaType.value.style(color: colors.onSurface),
        titleSmall: AaType.body.style(color: colors.onSurface),
        bodyLarge: AaType.body
            .style(color: colors.onSurface)
            .copyWith(fontSize: 16),
        bodyMedium: AaType.body.style(color: colors.onSurface),
        bodySmall: AaType.caption.style(color: colors.onSurfaceVariant),
        labelLarge: AaType.label.style(color: colors.onSurface),
        labelMedium: AaType.label.style(color: colors.onSurfaceVariant),
        labelSmall: AaType.caption.style(color: colors.onSurfaceVariant),
      ),
      appBarTheme: AppBarTheme(
        toolbarHeight: 64,
        titleSpacing: 24,
        backgroundColor: colors.surface,
        foregroundColor: colors.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: AaType.heading.style(color: colors.onSurface),
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: mode == AppThemeMode.light
              ? Brightness.dark
              : Brightness.light,
          statusBarBrightness: mode == AppThemeMode.light
              ? Brightness.light
              : Brightness.dark,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: colors.onSurfaceVariant,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colors.outlineVariant,
        thickness: .5,
        space: .5,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surfaceContainerHigh,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colors.surfaceContainerHigh,
        contentTextStyle: AaType.body.style(color: colors.onSurface),
        elevation: 0,
        behavior: SnackBarBehavior.fixed,
        shape: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
    );
  }
}
