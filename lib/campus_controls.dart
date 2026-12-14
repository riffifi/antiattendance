import 'package:material_ui/material_ui.dart';

import 'app_haptics.dart';
import 'frontend/flclashx/button.dart';
import 'frontend/flclashx/input.dart';
import 'frontend/flclashx/loading.dart';
import 'frontend/flclashx/switch.dart';
import 'icons/campus_icon.dart';

class CampusTextAction extends StatelessWidget {
  const CampusTextAction({
    super.key,
    required this.label,
    this.icon,
    this.tooltip,
    this.onPressed,
  });
  final String label;
  final IconData? icon;
  final String? tooltip;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) {
    final callback = onPressed;
    void activate() {
      AppHaptics.action(primary: false);
      callback!();
    }

    final action = callback == null ? null : activate;
    final glyph = icon;
    if (glyph != null) {
      return TonalButtonTheme(
        size: TonalButtonSize.docked,
        child: IconButton(
          tooltip: tooltip ?? label,
          onPressed: action,
          icon: CampusIcon(glyph, size: 20),
        ),
      );
    }
    return Tooltip(
      message: tooltip ?? label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 112),
        child: TextButton(
          onPressed: action,
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          child: Text(label, textAlign: TextAlign.center),
        ),
      ),
    );
  }
}

class CampusCheckbox extends StatelessWidget {
  const CampusCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final bool? value;
  final ValueChanged<bool?>? onChanged;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 48,
    height: 48,
    child: Center(
      child: CommonCheckBox(
        isCircle: true,
        value: value,
        onChanged: onChanged == null
            ? null
            : (value) {
                AppHaptics.selection();
                onChanged!(value);
              },
      ),
    ),
  );
}

class CampusRadio<T> extends StatelessWidget {
  const CampusRadio({
    super.key,
    required this.value,
    required this.groupValue,
    required this.onChanged,
  });
  final T value;
  final T? groupValue;
  final ValueChanged<T?>? onChanged;
  @override
  Widget build(BuildContext context) => Semantics(
    inMutuallyExclusiveGroup: true,
    child: CampusCheckbox(
      value: value == groupValue,
      onChanged: onChanged == null ? null : (_) => onChanged!(value),
    ),
  );
}

class CampusSwitch extends StatelessWidget {
  const CampusSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.label = '',
  });
  final bool value;
  final String label;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context) => CommonSwitch(
    semanticLabel: label.isEmpty ? null : label,
    value: value,
    onChanged: onChanged == null
        ? null
        : (value) {
            AppHaptics.selection();
            onChanged!(value);
          },
  );
}

class CampusProgress extends StatelessWidget {
  const CampusProgress.linear({
    super.key,
    this.value,
    this.strokeWidth = 2,
    this.color,
    this.trackColor,
  }) : compact = false;
  const CampusProgress.compact({
    super.key,
    this.value,
    this.strokeWidth = 2,
    this.color,
    this.trackColor,
  }) : compact = true;
  final Color? color;
  final Color? trackColor;
  final double? value;
  final double strokeWidth;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final label = MaterialLocalizations.of(context)
        .refreshIndicatorSemanticLabel;
    if (compact && value == null) {
      return CommonCircleLoading(size: 24, color: color, semanticLabel: label);
    }
    if (compact) {
      return SizedBox.square(
        dimension: 24,
        child: CircularProgressIndicator(
          value: value,
          strokeWidth: strokeWidth,
          color: color,
          backgroundColor: trackColor,
          semanticsLabel: label,
        ),
      );
    }
    return LinearProgressIndicator(
      value: value,
      minHeight: strokeWidth,
      color: color,
      backgroundColor: trackColor,
      semanticsLabel: label,
    );
  }
}

abstract final class CampusNotice {
  static void show(BuildContext context, {required String message}) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }
}
