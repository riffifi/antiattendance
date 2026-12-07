import 'package:flutter/material.dart';

import '../expressive.dart';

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
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final option in options)
        ChoiceChip(
          label: Text(labelFor(option)),
          selected: option == value,
          onSelected: onChanged == null
              ? null
              : (selected) {
                  if (selected && value != option) onChanged!(option);
                },
        ),
    ],
  );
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
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onChanged == null || options.isEmpty
        ? null
        : () async {
            final result = await showChoicePage<int>(
              context,
              title: label,
              options: [
                for (final (index, option) in options.indexed)
                  ChoiceOption(
                    value: index,
                    label: option,
                    selected: index == selected,
                  ),
              ],
            );
            if (context.mounted && result != null) onChanged!(result);
          },
    icon: const Icon(Icons.expand_more_rounded),
    label: Text(
      selected >= 0 && selected < options.length ? options[selected] : label,
    ),
  );
}
