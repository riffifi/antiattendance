import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:brockmann/brockmann.dart';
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
    final brockmann = _AATheme(mode);
    final base = brockmann.material;
    final scheme = ColorScheme.fromSeed(
      seedColor: systemAccent ?? const Color(0xff455be0),
      brightness: brockmann.brightness,
    );
    final colors = mode == AppThemeMode.amoled
        ? scheme.copyWith(
            surface: Colors.black,
            surfaceContainerLowest: Colors.black,
          )
        : scheme;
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
        headlineLarge: BrockmannType.title.style(color: brockmann.foreground),
        headlineMedium: BrockmannType.heading.style(
          color: brockmann.foreground,
        ),
        headlineSmall: BrockmannType.heading.style(color: brockmann.foreground),
        titleLarge: BrockmannType.heading.style(color: brockmann.foreground),
        titleMedium: BrockmannType.value.style(color: brockmann.foreground),
        titleSmall: BrockmannType.body.style(color: brockmann.foreground),
        bodyLarge: BrockmannType.body
            .style(color: brockmann.foreground)
            .copyWith(fontSize: 16),
        bodyMedium: BrockmannType.body.style(color: brockmann.foreground),
        bodySmall: BrockmannType.caption.style(color: brockmann.secondary),
        labelLarge: BrockmannType.label.style(color: brockmann.foreground),
        labelMedium: BrockmannType.label.style(color: brockmann.secondary),
        labelSmall: BrockmannType.caption.style(color: brockmann.secondary),
      ),
      appBarTheme: AppBarTheme(
        toolbarHeight: 64,
        titleSpacing: 24,
        backgroundColor: colors.surface,
        foregroundColor: brockmann.foreground,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: BrockmannType.value.style(color: brockmann.foreground),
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
          foregroundColor: brockmann.secondary,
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
        color: brockmann.line,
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
        contentTextStyle: BrockmannType.body.style(color: brockmann.foreground),
        elevation: 0,
        behavior: SnackBarBehavior.fixed,
        shape: Border(top: BorderSide(color: brockmann.line)),
      ),
    );
  }
}

/// Preserve distinct dark/AMOLED choices while using Brockmann's token system.
class _AATheme extends BrockmannThemeData {
  const _AATheme(this.mode)
    : super(
        brightness: mode == AppThemeMode.light
            ? Brightness.light
            : Brightness.dark,
        accent: mode == AppThemeMode.light
            ? const Color(0xff244bd8)
            : const Color(0xff91aaff),
        tilt: false,
        style: BrockmannStyle.wp8,
      );
  final AppThemeMode mode;
  @override
  Color get background => switch (mode) {
    AppThemeMode.light => super.background,
    AppThemeMode.dark => const Color(0xff181818),
    AppThemeMode.amoled => Colors.black,
  };
  @override
  Color get surface => switch (mode) {
    AppThemeMode.light => super.surface,
    AppThemeMode.dark => const Color(0xff292929),
    AppThemeMode.amoled => Colors.black,
  };
}
