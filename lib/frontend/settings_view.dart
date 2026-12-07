import 'package:flutter/material.dart';

import '../campus_design.dart';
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
    child: ListView(
      padding: AaPageLayout.insets(context),
      children: [
        for (final (sectionIndex, section) in sections.indexed) ...[
          Padding(
            padding: EdgeInsets.only(
              left: AaPageLayout.titleNudge(context),
              right: AaPageLayout.titleNudge(context),
              top: sectionIndex == 0 ? 4 : 28,
              bottom: 2,
            ),
            child: Semantics(
              header: true,
              child: Text(
                section.title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Material(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(22),
            clipBehavior: Clip.antiAlias,
            child: Column(children: section.children),
          ),
        ],
      ],
    ),
  );
}
