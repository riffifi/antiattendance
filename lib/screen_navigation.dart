import 'frontend/frosted_header.dart';
import 'frontend/flclashx/button.dart';

import 'package:material_ui/material_ui.dart';

import 'app_haptics.dart';
import 'frontend/flclashx/icons/app_glyphs.dart';
import 'dock_items.dart';
import 'frontend/flclashx/icons/glyph_icon.dart';
import 'frontend/flclashx/navigation_dock.dart';
import 'frontend/flclashx/sidebar.dart';
import 'frontend/flclashx/typography.dart';
import 'frontend/page_layout.dart';
import 'l10n.dart';

/// Shared Material application frame with a floating dock on phones and sidebar on tablets.
/// The body keeps its identity across navigation and window-size changes.
class ScreenNavigation extends StatefulWidget {
  const ScreenNavigation({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.child,
    this.bottomAction,
    this.onOpenSettings,
    this.debugVisible = false,
    this.onRevealDebug,
    this.onDeveloper,
    this.order,
  });
  final int selectedIndex;
  final List<int>? order;
  final ValueChanged<int> onSelected;
  final Widget child;
  final Widget? bottomAction;
  final VoidCallback? onOpenSettings;
  final bool debugVisible;
  final VoidCallback? onRevealDebug;
  final VoidCallback? onDeveloper;

  @override
  State<ScreenNavigation> createState() => _ScreenNavigationState();
}

class _ScreenNavigationState extends State<ScreenNavigation> {
  bool _sidebarExpanded = true;
  int _pulls = 0;
  double _distance = 0;

  final _tapWindow = Stopwatch();
  int _attendanceTaps = 0;

  void _select(int position) {
    final index = widget.order?[position] ?? position;
    if (index == 0) {
      if (_tapWindow.elapsedMilliseconds > 1200) _attendanceTaps = 0;
      _tapWindow
        ..reset()
        ..start();
      if (++_attendanceTaps == 6) {
        _attendanceTaps = 0;
        (widget.onDeveloper ?? widget.onRevealDebug)?.call();
      }
    } else {
      _attendanceTaps = 0;
    }
    _pulls = 0;
    if (index == widget.selectedIndex) return;
    FocusManager.instance.primaryFocus?.unfocus();
    AppHaptics.selection();
    widget.onSelected(index);
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order ?? [0, 1, 2, 3, if (widget.debugVisible) -1];
    final labels = dockLabels(context);
    if (widget.onOpenSettings == null) {
      labels[3] = tr(context, 'Настройки', 'Settings');
    }
    final destinations = [
      for (final id in order)
        id < 0 ? tr(context, 'Разработчик', 'Developer') : labels[id],
    ];
    final glyphs = [
      for (final id in order)
        id < 0
            ? AppGlyphs.code
            : id == 3 && widget.onOpenSettings == null
            ? AppGlyphs.settings
            : dockIcons[id],
    ];
    final hidden =
        widget.order != null && !order.contains(widget.selectedIndex);
    final selected = hidden
        ? order.indexOf(3)
        : widget.order == null
        ? widget.selectedIndex
        : order.indexOf(widget.selectedIndex);
    final service = widget.order != null && widget.selectedIndex >= 4;
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final bottomAction = widget.bottomAction;
    return Scaffold(
      extendBody: !wide,
      extendBodyBehindAppBar: widget.order != null && !service,
      appBar: service
          ? null
          : AppBar(
              leading: hidden
                  ? Center(
                      child: TonalButtonTheme(
                        child: ElasticPress(
                          child: BackButton(
                            onPressed: () => widget.onSelected(3),
                          ),
                        ),
                      ),
                    )
                  : null,
              forceMaterialTransparency: true,
              flexibleSpace: const FrostedHeader(),
              titleSpacing: AaPageLayout.gutter(context),
              titleTextStyle: AppTextStyle.pageTitle.of(context),
              title: Text(
                labels.length > widget.selectedIndex && widget.order != null
                    ? labels[widget.selectedIndex]
                    : destinations[selected],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              actions: [
                if (widget.onOpenSettings != null)
                  IconButton(
                    tooltip: tr(context, 'Настройки', 'Settings'),
                    onPressed: widget.onOpenSettings,
                    icon: const GlyphIcon(AppGlyphs.settings),
                  ),
                if (widget.onRevealDebug != null)
                  GestureDetector(
                    key: const ValueKey('app-diagnostics-gesture'),
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragStart: (_) => _distance = 0,
                    onVerticalDragUpdate: (event) =>
                        _distance += event.delta.dy,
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
      bottomNavigationBar: wide
          ? bottomAction == null
                ? null
                : SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: NavigationDock.alignContent(
                        count: destinations.length,
                        child: bottomAction,
                      ),
                    ),
                  )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (bottomAction != null)
                  NavigationDock.alignContent(
                    count: destinations.length,
                    child: bottomAction,
                  ),
                NavigationDock(
                  selectedIndex: selected,
                  onSelected: _select,
                  destinations: [
                    for (final (index, label) in destinations.indexed)
                      NavigationDockDestination(
                        glyph: glyphs[index],
                        label: label,
                      ),
                  ],
                ),
              ],
            ),
      body: SafeArea(
        top: false,
        bottom: wide || service,
        child: Row(
          children: [
            if (wide)
              SafeArea(
                bottom: false,
                child: NavigationSidebar(
                  expanded: _sidebarExpanded,
                  onToggle: () =>
                      setState(() => _sidebarExpanded = !_sidebarExpanded),
                  selectedIndex: selected,
                  onSelected: _select,
                  destinations: [
                    for (final (index, label) in destinations.indexed)
                      SidebarDestination(glyph: glyphs[index], label: label),
                  ],
                ),
              ),
            Expanded(
              key: const ValueKey('workspace-body'),
              child: widget.child,
            ),
          ],
        ),
      ),
    );
  }
}
