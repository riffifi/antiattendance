import 'package:material_ui/material_ui.dart';

import 'flclashx/icons/app_glyphs.dart';
import 'flclashx/icons/glyph_icon.dart';
import 'flclashx/popup.dart';
import 'flclashx/surface.dart';
import 'flclashx/segmented_control.dart';

class AaPressable extends StatelessWidget {
  const AaPressable({
    super.key,
    required this.builder,
    this.label = '',
    this.selected = false,
    this.excludeSemantics = true,
    this.onPressed,
    this.tooltip,
    this.onLongPress,
  });
  final Widget Function(BuildContext, bool) builder;
  final String label;
  final bool selected, excludeSemantics;
  final VoidCallback? onPressed, onLongPress;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final surface = Material(
      type: MaterialType.transparency,
      child: _PressSurface(
        builder: builder,
        onPressed: onPressed,
        onLongPress: onLongPress,
      ),
    );
    final target = tooltip == null
        ? surface
        : Tooltip(message: tooltip!, child: surface);
    if (label.isEmpty) return target;
    return Semantics(
      label: label,
      button: true,
      selected: selected,
      child: target,
    );
  }
}

class _PressSurface extends StatefulWidget {
  const _PressSurface({
    required this.builder,
    this.onPressed,
    this.onLongPress,
  });
  final Widget Function(BuildContext, bool) builder;
  final VoidCallback? onPressed, onLongPress;

  @override
  State<_PressSurface> createState() => _PressSurfaceState();
}

class _PressSurfaceState extends State<_PressSurface> {
  bool _pressed = false;
  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(16),
    onTap: widget.onPressed,
    onLongPress: widget.onLongPress,
    onHighlightChanged: (value) => setState(() => _pressed = value),
    child: widget.builder(context, _pressed),
  );
}

class AaSegments<T> extends StatelessWidget {
  const AaSegments({
    super.key,
    required this.options,
    required this.value,
    required this.labelFor,
    this.onChanged,
  });
  final List<T> options;
  final T value;
  final String Function(T) labelFor;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) return const SizedBox.shrink();
    return SegmentedControl<T>(
      segments: [for (final option in options) (option, labelFor(option))],
      value: value,
      onChanged: onChanged,
    );
  }
}

class AaPicker extends StatelessWidget {
  const AaPicker({
    super.key,
    required this.label,
    required this.options,
    required this.selected,
    this.onChanged,
  });
  final String label;
  final List<String> options;
  final int selected;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) => CommonPopupBox(
    placement: PopupPlacement.overAnchorStart,
    targetBuilder: (open) => FilledButton.tonal(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        backgroundColor: context.raisedSurfaceLevel.colorOf(
          Theme.of(context).colorScheme,
        ),
        foregroundColor: Theme.of(context).colorScheme.onSurface,
      ),
      onPressed: onChanged == null || options.isEmpty ? null : open,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              selected >= 0 && selected < options.length
                  ? options[selected]
                  : label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          const GlyphIcon(AppGlyphs.chevronDown, size: 20),
        ],
      ),
    ),
    popupBuilder: (_) => CommonPopupMenu(
      items: [
        for (final (index, option) in options.indexed)
          CommonPopupMenuItem(
            label: option,
            checked: index == selected,
            onPressed: onChanged == null
                ? null
                : () {
                    if (context.mounted && index != selected) onChanged!(index);
                  },
          ),
      ],
    ),
  );
}
