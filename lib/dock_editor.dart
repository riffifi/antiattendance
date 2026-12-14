import 'package:material_ui/material_ui.dart';

import 'app_settings.dart';
import 'campus_design.dart';
import 'dock_items.dart';
import 'frontend/flclashx/icons/glyph_icon.dart';
import 'frontend/dashboard_card.dart';
import 'l10n.dart';

class DockEditor extends StatefulWidget {
  const DockEditor({super.key, required this.store});
  final AppSettingsStore store;
  @override
  State<DockEditor> createState() => _DockEditorState();
}

class _DockEditorState extends State<DockEditor> {
  List<int>? items;
  bool saving = false;
  @override
  void initState() {
    super.initState();
    widget.store.loadDock().catchError((_) => defaultDock).then((ids) {
      if (mounted) setState(() => items = [...ids]);
    });
  }

  Future<void> save() async {
    setState(() => saving = true);
    try {
      await widget.store.saveDock(items!);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() => saving = false);
      CampusNotice.show(
        context,
        message: tr(
          context,
          'Не удалось сохранить оформление.',
          'Could not save appearance.',
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final names = dockLabels(context);
    final ids = items;
    return CampusScaffold(
      scrollBehind: true,
      appBar: CampusAppBar(
        title: Text(tr(context, 'Панель навигации', 'Navigation bar')),
        actions: [
          IconButton(
            tooltip: tr(context, 'Сбросить', 'Reset'),
            icon: const Icon(Icons.restart_alt_rounded),
            onPressed: saving || ids == null
                ? null
                : () => setState(() => items = [...defaultDock]),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: CampusButton.filled(
            onPressed: ids == null || saving ? null : save,
            child: Text(tr(context, 'Сохранить', 'Save')),
          ),
        ),
      ),
      body: ids == null
          ? const Center(child: CampusProgress.compact())
          : TopBarScroll(
              builder: (inset) => ListView(
                padding: inset + const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  Text(
                    tr(
                      context,
                      'Перетащите вкладки, чтобы изменить порядок. Можно выбрать до пяти.',
                      'Drag to reorder. Choose up to five tabs.',
                    ),
                  ),
                  const SizedBox(height: 16),
                  DashboardCard(
                    child: ReorderableListView(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      buildDefaultDragHandles: false,
                      onReorderItem: (from, to) => setState(() {
                        final id = ids.removeAt(from);
                        ids.insert(to, id);
                      }),
                      children: [
                        for (final (i, id) in ids.indexed)
                          Material(
                            key: ValueKey('dock-$id'),
                            color: Colors.transparent,
                            child: Row(
                              children: [
                                GlyphIcon(dockIcons[id], size: 22),
                                const SizedBox(width: 12),
                                Expanded(child: Text(names[id])),
                                if (id != 0 && id != 3)
                                  IconButton(
                                    tooltip: tr(context, 'Убрать', 'Remove'),
                                    onPressed: () =>
                                        setState(() => ids.remove(id)),
                                    icon: const Icon(
                                      Icons.remove_circle_outline_rounded,
                                    ),
                                  ),
                                ReorderableDragStartListener(
                                  index: i,
                                  child: const SizedBox.square(
                                    dimension: 48,
                                    child: Icon(Icons.drag_handle_rounded),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    tr(context, 'Доступные экраны', 'Available screens'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 10),
                  DashboardCard(
                    child: Column(
                      children: [
                        for (int id = 1; id < names.length; id++)
                          if (!ids.contains(id))
                            CampusListItem(
                              headline: names[id],
                              leading: GlyphIcon(dockIcons[id], size: 22),
                              trailing: Icon(
                                Icons.add_circle_outline_rounded,
                                color: ids.length >= 5
                                    ? Theme.of(context).disabledColor
                                    : null,
                              ),
                              onTap: ids.length >= 5
                                  ? null
                                  : () => setState(() => ids.add(id)),
                            ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
