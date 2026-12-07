import 'package:flutter/material.dart';

enum AaType {
  display,
  title,
  heading,
  value,
  body,
  label,
  caption,
  monoValue;

  TextStyle style({Color? color, double? weight}) {
    final (size, defaultWeight) = switch (this) {
      AaType.display => (48.0, 700.0),
      AaType.title => (28.0, 700.0),
      AaType.heading => (22.0, 650.0),
      AaType.value => (18.0, 600.0),
      AaType.body => (15.0, 400.0),
      AaType.label => (13.0, 600.0),
      AaType.caption => (12.0, 400.0),
      AaType.monoValue => (14.0, 500.0),
    };
    return TextStyle(
      fontFamily: this == AaType.monoValue ? 'GeistMono' : 'Geist',
      fontSize: size,
      height: 1.3,
      fontVariations: [FontVariation.weight(weight ?? defaultWeight)],
      color: color,
    );
  }
}

class AaText extends StatelessWidget {
  const AaText(
    this.text, {
    super.key,
    this.role = AaType.body,
    this.color,
    this.weight,
    this.maxLines,
    this.overflow,
    this.textAlign,
    this.softWrap,
    this.semanticsLabel,
  });

  final String text;
  final AaType role;
  final Color? color;
  final double? weight;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  final bool? softWrap;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: role.style(
      color: color ?? Theme.of(context).colorScheme.onSurface,
      weight: weight,
    ),
    maxLines: maxLines,
    overflow: overflow,
    textAlign: textAlign,
    softWrap: softWrap,
    semanticsLabel: semanticsLabel,
  );
}

extension AaAppearance on BuildContext {
  AaAppearanceTokens get appearance => AaAppearanceTokens(Theme.of(this));
}

class AaAppearanceTokens {
  const AaAppearanceTokens(this.theme);
  final ThemeData theme;
  ColorScheme get _scheme => theme.colorScheme;
  Color get accent => _scheme.primary;
  Color get accentText => _scheme.primary;
  Color get onAccent => _scheme.onPrimary;
  Color get background => theme.scaffoldBackgroundColor;
  Color get surface => _scheme.surfaceContainerLow;
  Color get foreground => _scheme.onSurface;
  Color get secondary => _scheme.onSurfaceVariant;
  Color get danger => _scheme.error;
  Color get line => _scheme.outlineVariant;
  Color get disabled => theme.disabledColor;
  Color get lineStrong => _scheme.outline;
  bool get light => theme.brightness == Brightness.light;
  bool motionReduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);
  Duration duration(BuildContext context, int milliseconds) =>
      motionReduced(context)
      ? Duration.zero
      : Duration(milliseconds: milliseconds);
}
