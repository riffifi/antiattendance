import 'package:antiattendance/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

double contrast(Color a, Color b) {
  final first = a.computeLuminance();
  final second = b.computeLuminance();
  return first > second
      ? (first + .05) / (second + .05)
      : (second + .05) / (first + .05);
}

void main() {
  test('every accent stays readable in all appearances', () {
    for (final mode in AppThemeMode.values) {
      for (final accent in AppAccent.values) {
        final scheme = AppTheme.build(mode, accent: accent).colorScheme;
        expect(scheme.primary, accent.color);
        expect(
          contrast(scheme.primary, scheme.onPrimary),
          greaterThanOrEqualTo(4.5),
        );
      }
    }
  });

  test('AMOLED uses a black canvas with visible tonal controls', () {
    final dark = AppTheme.build(AppThemeMode.dark);
    final amoled = AppTheme.build(AppThemeMode.amoled);
    expect(dark.scaffoldBackgroundColor, isNot(Colors.black));
    expect(dark.colorScheme.surface, dark.scaffoldBackgroundColor);
    expect(amoled.scaffoldBackgroundColor, Colors.black);
    expect(amoled.colorScheme.surface, Colors.black);
    expect(amoled.colorScheme.surfaceContainerHigh, isNot(Colors.black));
    expect(amoled.colorScheme.surfaceContainerLowest, Colors.black);
  });
  for (final mode in AppThemeMode.values) {
    {
      test('$mode keeps text readable with a neutral palette', () {
        final scheme = AppTheme.build(mode).colorScheme;
        expect(
          contrast(scheme.primary, scheme.onPrimary),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(scheme.primaryContainer, scheme.onPrimaryContainer),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(scheme.surface, scheme.onSurface),
          greaterThanOrEqualTo(4.5),
        );
      });
    }
  }
}
