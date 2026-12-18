import 'edition.dart';
import 'frontend/frosted_header.dart';

import 'package:antiattendance/frontend/material_controls.dart';
import 'package:antiattendance/frontend/flclashx/icons/app_glyphs.dart';
import 'package:antiattendance/frontend/flclashx/icons/glyph_icon.dart';
import 'package:antiattendance/frontend/flclashx/button.dart';
import 'package:antiattendance/frontend/flclashx/input.dart';
import 'package:antiattendance/frontend/flclashx/navigation_dock.dart'
    show ElasticPress;
import 'package:antiattendance/frontend/flclashx/metrics.dart';
import 'package:antiattendance/frontend/flclashx/shape.dart';
import 'package:antiattendance/frontend/flclashx/typography.dart';
import 'package:antiattendance/frontend/typography.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_haptics.dart';

import 'package:flutter_svg/flutter_svg.dart';

import 'app_theme.dart';
export 'campus_controls.dart';
export 'frontend/frosted_header.dart' show TopBarScroll;
export 'frontend/pull_to_refresh.dart';
export 'campus_models.dart';
import 'campus_models.dart';

/// Compact, outlined lettermark that remains readable in every appearance.
class CampusBrand extends StatelessWidget {
  const CampusBrand({
    super.key,
    this.width = 84,
    this.height = 38,
    this.label = 'AntiAttendance',
  });
  final double width;
  final double height;
  final String label;
  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    isLite ? 'icon/lite.svg' : 'icon/brand.svg',
    width: width,
    height: height,
    fit: BoxFit.contain,
    colorFilter: ColorFilter.mode(context.palette.ink, BlendMode.srcIn),
    semanticsLabel: isLite ? 'AA Lite' : label,
  );
}

/// Keeps supporting screens on the same reading column, including safe insets.
class CampusPageBody extends StatelessWidget {
  const CampusPageBody({
    super.key,
    required this.child,
    this.maxWidth = 960,
    this.safeBottom = true,
  });
  final Widget child;
  final double maxWidth;
  final bool safeBottom;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    bottom: safeBottom,
    child: Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SizedBox(width: double.infinity, child: child),
      ),
    ),
  );
}

// Shared typographic layout primitives.
class CampusHeader extends StatelessWidget {
  const CampusHeader({
    super.key,
    required this.title,
    this.subtitle = '',
    this.trailing,
    this.fitTitle = false,
  });
  final String title;
  final String subtitle;
  final Widget? trailing;
  final bool fitTitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 20),
      child: Wrap(
        spacing: 16,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AaText(title, role: AaType.title),
              if (subtitle.isNotEmpty)
                AaText(subtitle, color: context.appearance.secondary),
            ],
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Press feedback for content whose inner controls own the action callbacks.
class CampusPressable extends StatefulWidget {
  const CampusPressable({super.key, required this.child, this.enabled = true});
  final Widget child;
  final bool enabled;
  @override
  State<CampusPressable> createState() => _CampusPressableState();
}

class _CampusPressableState extends State<CampusPressable> {
  bool _pressed = false;
  Offset? _origin;
  void _release() {
    _origin = null;
    if (_pressed) setState(() => _pressed = false);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: !widget.enabled
        ? null
        : (event) {
            _origin = event.position;
            setState(() => _pressed = true);
          },
    onPointerMove: (event) {
      if (_origin != null && (event.position - _origin!).distance > 8) {
        _release();
      }
    },
    onPointerUp: (_) => _release(),
    onPointerCancel: (_) => _release(),
    child: AnimatedScale(
      duration: context.appearance.duration(context, _pressed ? 60 : 160),
      scale: _pressed && widget.enabled ? .985 : 1,
      child: widget.child,
    ),
  );
}

class CampusPanel extends StatelessWidget {
  const CampusPanel({
    super.key,
    required this.child,
    this.color,
    this.padding = const EdgeInsets.all(24),
  });
  final Widget child;
  final Color? color;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: color == null ? child : ColoredBox(color: color!, child: child),
  );
}

class CampusDisclosure extends StatefulWidget {
  const CampusDisclosure({
    super.key,
    required this.title,
    this.subtitle,
    required this.children,
  });
  final String title;
  final String? subtitle;
  final List<Widget> children;
  @override
  State<CampusDisclosure> createState() => _CampusDisclosureState();
}

class _CampusDisclosureState extends State<CampusDisclosure> {
  bool? _open;
  Object get _storageIdentifier =>
      ('campus-disclosure-expanded', widget.key ?? widget.title);
  bool get _expanded {
    if (_open != null) return _open!;
    return PageStorage.maybeOf(context)
            ?.readState(context, identifier: _storageIdentifier) ==
        true;
  }

  void _toggle() {
    final next = !_expanded;
    AppHaptics.selection();
    setState(() => _open = next);
    PageStorage.maybeOf(context)
        ?.writeState(context, next, identifier: _storageIdentifier);
  }

  @override
  Widget build(BuildContext context) {
    final open = _expanded;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: open,
          child: AaPressable(
            label: [
              widget.title,
              widget.subtitle,
            ].whereType<String>().join('. '),
            onPressed: _toggle,
            builder: (context, pressed) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AaText(
                          widget.title,
                          role: AaType.value,
                          weight: 400,
                          color: pressed
                              ? context.appearance.accent
                              : context.appearance.foreground,
                        ),
                        if (widget.subtitle != null) ...[
                          const SizedBox(height: 6),
                          AaText(
                            widget.subtitle!,
                            role: AaType.caption,
                            color: context.appearance.secondary,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  ExcludeSemantics(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(
                            width: 14,
                            height: 1.5,
                            color: context.appearance.foreground,
                          ),
                          AnimatedContainer(
                            key: const ValueKey('disclosure-vertical-stroke'),
                            duration: context.appearance.motionReduced(context)
                                ? Duration.zero
                                : context.appearance.duration(context, 160),
                            curve: Curves.easeInOutCubic,
                            width: 1.5,
                            height: open ? 0 : 14,
                            color: context.appearance.foreground,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (context.appearance.motionReduced(context)) ...[
          if (open) ...widget.children,
        ] else
          AnimatedSize(
            duration: context.appearance.duration(context, 160),
            curve: Curves.easeInOutCubic,
            alignment: Alignment.topCenter,
            child: open
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: widget.children,
                  )
                : const SizedBox(width: double.infinity),
          ),
      ],
    );
  }
}

/// Small state-label changes, without duplicate accessibility announcements.
class CampusValueTransition extends StatelessWidget {
  const CampusValueTransition(
    this.text, {
    super.key,
    this.role = AaType.body,
    this.color,
  });
  final String text;
  final AaType role;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    if (context.appearance.motionReduced(context)) {
      return AaText(text, role: role, color: color);
    }
    final duration = context.appearance.duration(context, 140);
    return AnimatedSize(
      duration: duration,
      curve: Curves.easeOutCubic,
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: double.infinity,
        child: AnimatedSwitcher(
          duration: duration,
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, .08),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          layoutBuilder: (current, previous) => Stack(
            clipBehavior: Clip.none,
            alignment: AlignmentDirectional.topStart,
            children: [
              for (final child in previous)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: ExcludeSemantics(child: IgnorePointer(child: child)),
                ),
              ?current,
            ],
          ),
          child: AaText(text, key: ValueKey(text), role: role, color: color),
        ),
      ),
    );
  }
}

/// Search results enter once; ordinary rebuilds do not replay their animation.
class CampusReveal extends StatelessWidget {
  const CampusReveal({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (context.appearance.motionReduced(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: context.appearance.duration(context, 140),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 4 * (1 - value)),
          child: child,
        ),
      ),
    );
  }
}

class CampusSectionTitle extends StatelessWidget {
  const CampusSectionTitle(this.title, {super.key});
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Semantics(
      header: true,
      child: AaText(
        title.toLowerCase(),
        role: AaType.value,
        weight: 400,
        color: context.appearance.accent,
      ),
    ),
  );
}

class CampusButton extends StatelessWidget {
  const CampusButton.filled({
    super.key,
    required this.onPressed,
    required this.child,
  }) : style = CampusButtonStyle.filled;
  const CampusButton.text({
    super.key,
    required this.onPressed,
    required this.child,
  }) : style = CampusButtonStyle.text;
  const CampusButton.action({
    super.key,
    required this.onPressed,
    required Widget label,
    this.style = CampusButtonStyle.filled,
  }) : child = label;
  final VoidCallback? onPressed;
  final Widget child;
  final CampusButtonStyle style;

  @override
  Widget build(BuildContext context) {
    final action = onPressed;
    void activate() {
      AppHaptics.action(primary: style == CampusButtonStyle.filled);
      action!();
    }

    final callback = action == null ? null : activate;
    final label = DefaultTextStyle.merge(
      textAlign: TextAlign.center,
      child: child is Text && (child as Text).data != null
          ? Text(
              (child as Text).data!,
              style: (child as Text).style,
              textAlign: TextAlign.center,
            )
          : child,
    );
    return switch (style) {
      CampusButtonStyle.filled => ElasticPress(
        enabled: callback != null,
        child: FilledButton(
          style: ElasticPress.buttonStyle,
          onPressed: callback,
          child: label,
        ),
      ),
      CampusButtonStyle.tonal
          when child is Text && (child as Text).data != null =>
        TonalButton(
          size: TonalButtonSize.docked,
          label: (child as Text).data!,
          onPressed: callback,
        ),
      CampusButtonStyle.tonal => TonalButtonTheme(
        size: TonalButtonSize.docked,
        child: FilledButton(onPressed: callback, child: label),
      ),
      CampusButtonStyle.outlined => OutlinedButton(
        onPressed: callback,
        child: label,
      ),
      CampusButtonStyle.text => ElasticPress(
        enabled: callback != null,
        child: TextButton(
          style: ElasticPress.buttonStyle,
          onPressed: callback,
          child: label,
        ),
      ),
    };
  }
}

class CampusNavigation extends StatelessWidget {
  const CampusNavigation({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.labels,
  });
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<String> labels;
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            for (final (index, label) in labels.indexed)
              ChoiceChip(
                label: Text(label),
                selected: selectedIndex == index,
                onSelected: (_) => onDestinationSelected(index),
              ),
          ],
        ),
      ),
    ),
  );
}

class CampusListItem extends StatelessWidget {
  const CampusListItem({
    super.key,
    required this.headline,
    this.supportingText,
    this.leading,
    this.trailing,
    this.actions,
    this.onTap,
    this.selected = false,
    this.showDivider = true,
    this.navigation = false,
  });
  final String headline;
  final String? supportingText;
  final Widget? leading;
  final Widget? trailing;
  final Widget? actions;
  final VoidCallback? onTap;
  final bool selected, showDivider;
  final bool navigation;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Material(
          color: selected ? scheme.secondaryContainer : Colors.transparent,
          shape: AppShape.md,
          clipBehavior: Clip.antiAlias,
          child: LayoutBuilder(
            builder: (context, bounds) => ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              minTileHeight: listRowMinHeight,
              minVerticalPadding: listRowVerticalPadding,
              titleTextStyle: AppTextStyle.body
                  .of(context)
                  .copyWith(color: scheme.onSurface),
              subtitleTextStyle: AppTextStyle.subheadline
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
              title: Text(headline),
              subtitle: supportingText == null ? null : Text(supportingText!),
              leading: leading,
              trailing: trailing == null
                  ? (navigation
                        ? const GlyphIcon(AppGlyphs.chevronForward, size: 20)
                        : null)
                  : ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: bounds.maxWidth * .42,
                      ),
                      child: trailing!,
                    ),
              selected: selected,
              onTap: onTap == null
                  ? null
                  : () {
                      AppHaptics.navigation();
                      onTap!();
                    },
            ),
          ),
        ),
        if (actions != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
              child: actions,
            ),
          ),
        if (showDivider)
          Divider(indent: leading == null ? 16 : 54, endIndent: 16),
      ],
    );
  }
}

class CampusTextField extends StatelessWidget {
  const CampusTextField({
    super.key,
    this.controller,
    this.label,
    this.placeholder,
    this.leading,
    this.trailing,
    this.autofocus = false,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.focusNode,
    this.obscureText = false,
    this.enabled = true,
    this.maxLength,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.textCapitalization = TextCapitalization.none,
    this.textAlign = TextAlign.start,
    this.suffixText,
    this.error,
  });
  final TextEditingController? controller;
  final String? label;
  final String? placeholder;
  final Widget? leading;
  final Widget? trailing;
  final bool autofocus;
  final bool autocorrect, enableSuggestions;
  final FocusNode? focusNode;
  final bool obscureText;
  final bool enabled;
  final int? maxLength;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextCapitalization textCapitalization;
  final TextAlign textAlign;
  final String? suffixText;
  final String? error;
  @override
  Widget build(BuildContext context) => FilledInputTheme(
    borderRadius: AppRadius.md,
    child: TextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      autocorrect: autocorrect,
      enableSuggestions: enableSuggestions,
      obscureText: obscureText,
      enabled: enabled,
      maxLength: maxLength,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      textCapitalization: textCapitalization,
      textAlign: textAlign,
      decoration: InputDecoration(
        labelText: label,
        floatingLabelBehavior: FloatingLabelBehavior.auto,
        hintText: placeholder,
        prefixIcon: leading,
        suffixIcon: trailing,
        suffixText: suffixText,
        errorText: error,
      ),
    ),
  );
}

class CampusScanFrame extends StatelessWidget {
  const CampusScanFrame({
    super.key,
    required this.size,
    required this.color,
    this.child,
  });
  final double size;
  final Color color;
  final Widget? child;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(foregroundPainter: _ScanCorners(color), child: child),
  );
}

class _ScanCorners extends CustomPainter {
  const _ScanCorners(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = color
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const inset = 2.0;
    final length = size.shortestSide * .17;
    for (final corner in [
      Offset(inset, inset),
      Offset(size.width - inset, inset),
      Offset(inset, size.height - inset),
      Offset(size.width - inset, size.height - inset),
    ]) {
      final dx = corner.dx < size.width / 2 ? 1.0 : -1.0;
      final dy = corner.dy < size.height / 2 ? 1.0 : -1.0;
      canvas.drawPath(
        Path()
          ..moveTo(corner.dx, corner.dy + dy * length)
          ..lineTo(corner.dx, corner.dy + dy * 10)
          ..quadraticBezierTo(
            corner.dx,
            corner.dy,
            corner.dx + dx * 10,
            corner.dy,
          )
          ..lineTo(corner.dx + dx * length, corner.dy),
        pen,
      );
    }
  }

  @override
  bool shouldRepaint(_ScanCorners oldDelegate) => oldDelegate.color != color;
}

/// A route is a typographic page, with a quiet command row above its title.
/// Feature pages own their scrolling and domain state; this frame owns insets.
class CampusScaffold extends StatelessWidget {
  const CampusScaffold({
    super.key,
    this.appBar,
    required this.body,
    this.bottomNavigationBar,
    this.backgroundColor,
    this.resizeToAvoidBottomInset = true,
    this.safeBottom = true,
    this.scrollBehind = false,
  });
  final bool scrollBehind;
  final CampusAppBar? appBar;
  final Widget body;
  final Widget? bottomNavigationBar;
  final Color? backgroundColor;
  final bool resizeToAvoidBottomInset;
  final bool safeBottom;

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBodyBehindAppBar: scrollBehind && appBar != null,
    appBar: appBar,
    backgroundColor: backgroundColor,
    resizeToAvoidBottomInset: resizeToAvoidBottomInset,
    bottomNavigationBar: bottomNavigationBar,
    body: SafeArea(
      top: appBar != null && !scrollBehind,
      bottom: safeBottom && bottomNavigationBar == null,
      child: body,
    ),
  );
}

class CampusAppBar extends StatelessWidget implements PreferredSizeWidget {
  const CampusAppBar({
    super.key,
    this.title,
    this.leading,
    this.actions,
    this.automaticallyImplyLeading = true,
    this.leadingWidth,
    this.centerTitle,
    this.preserveTitleCase = false,
    this.compact = false,
  });
  final Widget? title;
  final Widget? leading;
  final List<Widget>? actions;
  final bool automaticallyImplyLeading;
  final double? leadingWidth;
  final bool? centerTitle;
  final bool preserveTitleCase;
  final bool compact;
  @override
  Size get preferredSize => const Size.fromHeight(64);
  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context);
    final showDismiss =
        automaticallyImplyLeading && route?.impliesAppBarDismissal == true;
    final dismiss = route is PageRoute && route.fullscreenDialog
        ? const CloseButton()
        : const BackButton();
    return AppBar(
      forceMaterialTransparency: true,
      flexibleSpace: const FrostedHeader(),
      centerTitle: centerTitle,
      titleTextStyle: AppTextStyle.pageTitle.of(context),
      title: title,
      actions: actions,
      actionsPadding: const EdgeInsetsDirectional.only(end: 24),
      leadingWidth:
          leadingWidth ??
          TonalButtonSize.bar.button +
              (MediaQuery.sizeOf(context).width < 760 ? 32 : 40),
      automaticallyImplyLeading: automaticallyImplyLeading,
      leading:
          leading ??
          (showDismiss
              ? Center(
                  child: TonalButtonTheme(child: ElasticPress(child: dismiss)),
                )
              : null),
    );
  }
}

class AaRevealSlot extends StatelessWidget {
  const AaRevealSlot({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => child;
}

class AaResponsiveColumns extends StatelessWidget {
  const AaResponsiveColumns({
    super.key,
    required this.breakpoint,
    required this.flex,
    required this.spacing,
    required this.children,
  });
  final double breakpoint, spacing;
  final List<int> flex;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final wide = bounds.maxWidth >= breakpoint;
      return Flex(
        direction: wide ? Axis.horizontal : Axis.vertical,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (index, child) in children.indexed) ...[
            if (index != 0) SizedBox(width: spacing, height: spacing),
            if (wide) Expanded(flex: flex[index], child: child) else child,
          ],
        ],
      );
    },
  );
}
