import 'package:material_ui/material_ui.dart';

import 'flclashx/surface.dart';
import 'flclashx/typography.dart';

enum AaType {
  display(AppTextStyle.display, emphasized: true),
  title(AppTextStyle.title1, emphasized: true),
  heading(AppTextStyle.title2, emphasized: true),
  value(AppTextStyle.headline),
  body(AppTextStyle.subheadline),
  label(AppTextStyle.footnote, emphasized: true),
  caption(AppTextStyle.caption1),
  monoValue(AppTextStyle.footnote);

  const AaType(this.token, {this.emphasized = false});

  final AppTextStyle token;
  final bool emphasized;

  TextStyle style({Color? color, double? weight}) => TextStyle(
    fontFamily: this == AaType.monoValue ? 'GeistMono' : null,
    fontSize: token.size,
    height: token.leading / token.size,
    fontWeight: emphasized ? token.emphasizedWeight : token.weight,
    fontVariations: weight == null ? null : [FontVariation.weight(weight)],
    color: color,
  );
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
  Color get accentText => light ? _scheme.onPrimaryContainer : _scheme.primary;
  Color get onAccent => _scheme.onPrimary;
  Color get background => theme.scaffoldBackgroundColor;
  Color get surface => SurfaceLevel.card.colorOf(_scheme);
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
