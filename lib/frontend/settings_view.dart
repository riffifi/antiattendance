import 'package:material_ui/material_ui.dart';

import '../campus_design.dart';
import 'dashboard_card.dart';
import 'flclashx/icons/app_glyphs.dart';
import 'flclashx/icons/glyph_icon.dart';
import 'flclashx/metrics.dart';
import 'flclashx/popup.dart';
import 'flclashx/shape.dart';
import 'flclashx/typography.dart';
import 'page_layout.dart';

@immutable
class SettingsSection {
  const SettingsSection(this.title, this.children);
  final String title;
  final List<Widget> children;
}

class SettingsView extends StatelessWidget {
  const SettingsView({
    super.key,
    required this.embedded,
    required this.sections,
  });
  final bool embedded;
  final List<SettingsSection> sections;
  @override
  Widget build(BuildContext context) => CampusPageBody(
    safeBottom: !embedded,
    child: TopBarScroll(
      builder: (inset) => ListView(
        padding: inset + AaPageLayout.insets(context),
        children: [
          for (final section in sections) ...[
            Padding(
              padding: listHeaderPaddingOf(context),
              child: Semantics(
                header: true,
                child: Text(
                  section.title,
                  style: AppTextStyle.footnote
                      .of(context, emphasized: true)
                      .copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
            ),
            DashboardCard(
              radius: AppRadius.lg,
              padding: EdgeInsets.zero,
              child: Column(children: section.children),
            ),
          ],
        ],
      ),
    ),
  );
}

class SettingsChoiceRow<T> extends StatelessWidget {
  const SettingsChoiceRow({
    super.key,
    required this.title,
    required this.value,
    required this.options,
    required this.onChanged,
    this.iconFor,
    this.leading,
  });

  final String title;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T>? onChanged;
  final Widget Function(T)? iconFor;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => CommonPopupBox(
    targetBuilder: (open) => LayoutBuilder(
      builder: (context, bounds) {
        final inline =
            bounds.maxWidth >= 345 &&
            MediaQuery.textScalerOf(context).scale(16) <= 21;
        final label = options[value];
        return CampusListItem(
          headline: title,
          leading: leading ?? iconFor?.call(value),
          supportingText: inline ? null : label,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              if (inline && label != null)
                Flexible(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: AppTextStyle.subheadline
                        .of(context)
                        .copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ),
              const GlyphIcon(AppGlyphs.chevronDown, size: 20),
            ],
          ),
          onTap: onChanged == null ? null : open,
        );
      },
    ),
    popupBuilder: (_) => CommonPopupMenu(
      items: [
        for (final option in options.entries)
          CommonPopupMenuItem(
            label: option.value,
            icon: iconFor?.call(option.key),
            checked: option.key == value,
            onPressed: () {
              if (context.mounted && option.key != value) {
                onChanged?.call(option.key);
              }
            },
          ),
      ],
    ),
  );
}
