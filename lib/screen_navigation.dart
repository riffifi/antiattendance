import 'package:flutter/material.dart';

import 'app_haptics.dart';
import 'campus_design.dart';
import 'l10n.dart';

/// Shared Material application frame with a dock on phones and rail on tablets.
/// The body keeps its identity across navigation and window-size changes.
class ScreenNavigation extends StatefulWidget {
  const ScreenNavigation({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.child,
    this.debugVisible = false,
    this.onRevealDebug,
  });
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Widget child;
  final bool debugVisible;
  final VoidCallback? onRevealDebug;

  @override
  State<ScreenNavigation> createState() => _ScreenNavigationState();
}

class _ScreenNavigationState extends State<ScreenNavigation> {
  int _pulls = 0;
  double _distance = 0;

  void _select(int index) {
    _pulls = 0;
    if (index == widget.selectedIndex) return;
    FocusManager.instance.primaryFocus?.unfocus();
    AppHaptics.selection();
    widget.onSelected(index);
  }

  @override
  Widget build(BuildContext context) {
    final destinations = [
      tr(context, 'Посещаемость', 'Attendance'),
      tr(context, 'Расписание', 'Schedule'),
      tr(context, 'Пропуска', 'Passes'),
      tr(context, 'Настройки', 'Settings'),
      if (widget.debugVisible) tr(context, 'Разработчик', 'Developer'),
    ];
    const icons = [
      Icons.fact_check_outlined,
      Icons.calendar_today_outlined,
      Icons.badge_outlined,
      Icons.settings_outlined,
      Icons.code_rounded,
    ];
    const selectedIcons = [
      Icons.fact_check_rounded,
      Icons.calendar_month_rounded,
      Icons.badge_rounded,
      Icons.settings_rounded,
      Icons.code_rounded,
    ];
    final scheme = Theme.of(context).colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 760;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const CampusBrand(width: 42, height: 24),
            const SizedBox(width: 14),
            Flexible(
              child: Text(
                destinations[widget.selectedIndex],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          GestureDetector(
            key: const ValueKey('app-diagnostics-gesture'),
            behavior: HitTestBehavior.opaque,
            onVerticalDragStart: (_) => _distance = 0,
            onVerticalDragUpdate: (event) => _distance += event.delta.dy,
            onVerticalDragCancel: () => _pulls = 0,
            onVerticalDragEnd: (_) {
              if (_distance >= 80 &&
                  widget.selectedIndex == 0 &&
                  !widget.debugVisible) {
                if (++_pulls == 5) {
                  _pulls = 0;
                  widget.onRevealDebug?.call();
                }
              } else {
                _pulls = 0;
              }
            },
            child: const SizedBox(width: 48, height: 48),
          ),
        ],
      ),
      body: Row(
        children: [
          if (wide)
            NavigationRail(
              selectedIndex: widget.selectedIndex,
              onDestinationSelected: _select,
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (final (index, label) in destinations.indexed)
                  NavigationRailDestination(
                    icon: Icon(icons[index]),
                    selectedIcon: Icon(selectedIcons[index]),
                    label: Text(label),
                  ),
              ],
            ),
          Expanded(key: const ValueKey('workspace-body'), child: widget.child),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(26),
                child: NavigationBar(
                  height: 66,
                  backgroundColor: scheme.surfaceContainer,
                  indicatorColor: scheme.primaryContainer,
                  labelBehavior:
                      NavigationDestinationLabelBehavior.onlyShowSelected,
                  selectedIndex: widget.selectedIndex,
                  onDestinationSelected: _select,
                  destinations: [
                    for (final (index, label) in destinations.indexed)
                      NavigationDestination(
                        icon: Icon(icons[index]),
                        selectedIcon: Icon(selectedIcons[index]),
                        label: label,
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}
