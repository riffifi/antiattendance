import 'package:antiattendance/frontend/typography.dart';

import 'campus_design.dart';
import 'app_haptics.dart';
import 'frontend/page_layout.dart';
import 'l10n.dart';

import 'package:material_ui/material_ui.dart';

Future<T?> showExpressiveDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) => showDialog<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  builder: builder,
);

Future<T?> showExpressiveSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool showDragHandle = false,
  bool compact = false,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: showDragHandle,
  constraints: const BoxConstraints(maxWidth: 640),
  backgroundColor: context.appearance.surface,
  elevation: 0,
  sheetAnimationStyle: AnimationStyle(
    duration: context.appearance.duration(context, 220),
    reverseDuration: context.appearance.duration(context, 200),
  ),
  builder: (context) => AnimatedPadding(
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 160),
    curve: Curves.easeOutCubic,
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDragHandle) const SizedBox.shrink(),
          Align(
            alignment: Alignment.centerRight,
            child: CampusTextAction(
              label: tr(context, 'Закрыть', 'Close'),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          Flexible(
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: compact
                    ? SingleChildScrollView(child: builder(context))
                    : builder(context),
              ),
            ),
          ),
        ],
      ),
    ),
  ),
);

class ChoiceOption<T> {
  const ChoiceOption({
    required this.value,
    required this.label,
    this.supporting,
    this.selected = false,
    this.enabled = true,
  });
  final T value;
  final String label;
  final String? supporting;
  final bool selected, enabled;
}

/// Full-page choice list. Back returns null.
Future<T?> showChoicePage<T>(
  BuildContext context, {
  required String title,
  String? detail,
  required List<ChoiceOption<T>> options,
}) {
  var choosing = false;
  return Navigator.of(context).push<T>(
    MaterialPageRoute(
      builder: (context) => CampusScaffold(
        scrollBehind: true,
        appBar: CampusAppBar(title: Text(title.toLowerCase())),
        body: TopBarScroll(
          builder: (inset) => ListView(
            padding: inset + AaPageLayout.insets(context),
            children: [
              if (detail != null) ...[
                AaText(detail),
                const SizedBox(height: 12),
              ],
              for (final option in options)
                CampusListItem(
                  showDivider: false,
                  headline: option.label,
                  supportingText: option.supporting,
                  trailing: option.selected
                      ? Icon(
                          Icons.check_rounded,
                          size: 20,
                          color: context.appearance.accent,
                        )
                      : null,
                  onTap: option.enabled
                      ? () {
                          if (choosing ||
                              ModalRoute.of(context)?.isCurrent == false) {
                            return;
                          }
                          choosing = true;
                          Navigator.pop(context, option.value);
                        }
                      : null,
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Route-backed picker with wrapped labels and native back handling.
class AppPassPicker extends StatelessWidget {
  const AppPassPicker({
    super.key,
    required this.items,
    required this.enabled,
    required this.hint,
    required this.onChanged,
  });
  final List<PassPickerItem<String>> items;
  final bool enabled;
  final String hint;
  final ValueChanged<List<PassPickerItem<String>>> onChanged;

  @override
  Widget build(BuildContext context) {
    final selected = items.indexWhere((item) => item.selected);
    return OutlinedButton.icon(
      icon: const Icon(Icons.expand_more_rounded),
      label: Text(selected < 0 ? hint : items[selected].label),
      onPressed: !enabled
          ? null
          : () async {
              final item = await showChoicePage<PassPickerItem<String>>(
                context,
                title: hint,
                options: [
                  for (final item in items)
                    ChoiceOption(
                      value: item,
                      label: item.label,
                      selected: item.selected,
                      enabled: !item.disabled,
                    ),
                ],
              );
              if (context.mounted && item != null) {
                AppHaptics.selection();
                onChanged([item]);
              }
            },
    );
  }
}

class AppActionMenu extends StatelessWidget {
  const AppActionMenu({
    super.key,
    required this.entries,
    this.title,
    required this.anchorBuilder,
    required this.onSelected,
  });
  final List<CampusMenuEntry> entries;
  final String? title;
  final CampusMenuAnchorBuilder anchorBuilder;
  final ValueChanged<Object?> onSelected;

  @override
  Widget build(BuildContext context) => anchorBuilder(context, () async {
    final options = [
      for (final entry in entries)
        ChoiceOption(
          value: entry,
          label: entry.label,
          supporting: entry.supportingText,
          enabled: entry.enabled,
        ),
    ];
    final selected = await showChoicePage<CampusMenuEntry>(
      context,
      title: title ?? tr(context, 'управление', 'manage'),
      options: options,
    );
    if (selected != null && context.mounted) {
      selected.onPressed?.call();
      onSelected(selected.value);
    }
  });
}
