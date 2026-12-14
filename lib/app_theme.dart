import 'package:antiattendance/frontend/typography.dart';

import 'frontend/flclashx/color.dart';
import 'frontend/flclashx/cursor.dart';
import 'frontend/flclashx/icons/app_glyphs.dart';
import 'frontend/flclashx/icons/glyph_icon.dart';
import 'frontend/flclashx/page_transition.dart';
import 'frontend/flclashx/shape.dart';
import 'frontend/flclashx/surface.dart';
import 'frontend/flclashx/typography.dart';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

enum AppThemeMode { light, dark, amoled }

enum AppAccent {
  teal(Color(0xff00aba9)),
  blue(Color(0xff648dff)),
  violet(Color(0xffaa83f6)),
  amber(Color(0xffe6a824)),
  rose(Color(0xffe67b99)),
  green(Color(0xff65aa62));

  const AppAccent(this.color);
  final Color color;
}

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

  static final _cache =
      <(AppThemeMode, AppAccent, TargetPlatform), ThemeData>{};

  static ThemeData build(
    AppThemeMode mode, {
    AppAccent accent = AppAccent.teal,
  }) => _cache.putIfAbsent((
    mode,
    accent,
    defaultTargetPlatform,
  ), () => _build(mode, accent.color));

  static ThemeData _build(AppThemeMode mode, Color accent) {
    final brightness = mode == AppThemeMode.light
        ? Brightness.light
        : Brightness.dark;
    final colors = seededColorScheme(seedColor: accent, brightness: brightness)
        .toPureBlack(mode == AppThemeMode.amoled)
        .copyWith(
          primary: accent,
          onPrimary: Colors.black,
          surfaceTint: accent,
        );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values)
            platform: const SharedXTransitionsBuilder(),
        },
      ),
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (context) =>
            GlyphIcon(AppGlyphs.backFor(Theme.of(context).platform)),
        closeButtonIconBuilder: (_) => const GlyphIcon(AppGlyphs.close),
      ),
    );
    return base
        .copyWith(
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
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
              foregroundColor: brightness == Brightness.light
                  ? colors.onPrimaryContainer
                  : colors.primary,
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
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
            ),
          ),
          snackBarTheme: SnackBarThemeData(
            backgroundColor: colors.surfaceContainerHigh,
            contentTextStyle: AaType.body.style(color: colors.onSurface),
            elevation: 0,
            behavior: SnackBarBehavior.fixed,
            shape: Border(top: BorderSide(color: colors.outlineVariant)),
          ),
        )
        .withAppShapes
        .withAppSurfaces
        .withAppTypography
        .withPointerCursor;
  }
}
