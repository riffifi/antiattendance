import 'package:material_ui/material_ui.dart';

import 'campus_design.dart';
import 'frontend/dashboard_card.dart';
import 'l10n.dart';
import 'moodle_report.dart';
import 'university_directory.dart';

class UniversityDirectoryPage extends StatefulWidget {
  const UniversityDirectoryPage({
    super.key,
    this.handbook = false,
    this.item,
    this.catalog = false,
  });
  final bool handbook, catalog;
  final DirectoryItem? item;
  @override
  State<UniversityDirectoryPage> createState() =>
      _UniversityDirectoryPageState();
}

class _UniversityDirectoryPageState extends State<UniversityDirectoryPage> {
  final directory = UniversityDirectory();
  final input = TextEditingController();
  late DirectoryItem active;
  int ticket = 0, page = 0;
  bool busy = false, failed = false, more = false, offline = false;
  final rows = <DirectoryItem>[];
  List<String> paragraphs = [];
  DirectoryItem get root =>
      widget.item ??
      DirectoryItem(
        widget.handbook ? DirectoryKind.handbook : DirectoryKind.catalog,
        '',
        '',
      );
  @override
  void initState() {
    super.initState();
    active = root;
    if (!personal) load();
  }

  @override
  void dispose() {
    directory.close();
    input.dispose();
    super.dispose();
  }

  Future<void> load({bool append = false}) async {
    final request = ++ticket;
    final next = append ? page + 1 : 0;
    setState(() {
      busy = true;
      failed = false;
      if (!append) {
        rows.clear();
        paragraphs = [];
        more = false;
        offline = false;
      }
    });
    try {
      final data = await directory.load(active, page: next);
      if (!mounted || ticket != request) return;
      page = next;
      rows.addAll(data.rows);
      paragraphs = data.paragraphs;
      more = data.more;
      offline = offline || data.offline;
    } catch (_) {
      if (mounted && ticket == request) failed = true;
    } finally {
      if (mounted && ticket == request) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  bool get personal =>
      !widget.catalog && !widget.handbook && widget.item == null;
  void search(String text) {
    FocusScope.of(context).unfocus();
    final query = text.trim();
    active = query.isEmpty
        ? root
        : DirectoryItem(DirectoryKind.search, query, query);
    load();
  }

  @override
  Widget build(BuildContext context) {
    if (personal) {
      return MoodleHome(
        catalogBuilder: (_) => const UniversityDirectoryPage(catalog: true),
      );
    }
    final theme = Theme.of(context);
    final title =
        widget.item?.title ??
        (widget.handbook
            ? tr(context, 'Справочник студента', 'Student handbook')
            : tr(context, 'Каталог', 'Catalog'));
    final detail =
        active.kind == DirectoryKind.article ||
        active.kind == DirectoryKind.course;
    return CampusScaffold(
      scrollBehind: true,
      appBar: CampusAppBar(
        title: Text(
          detail
              ? (active.kind == DirectoryKind.course
                    ? tr(context, 'Курсы', 'Courses')
                    : tr(context, 'Справочник студента', 'Student handbook'))
              : title,
        ),
        actions: [
          IconButton(
            tooltip: tr(context, 'Обновить', 'Refresh'),
            icon: const Icon(Icons.refresh_rounded),
            onPressed: busy ? null : () => load(),
          ),
        ],
      ),
      body: TopBarScroll(
        builder: (inset) => ListView(
          padding: inset + const EdgeInsets.fromLTRB(16, 6, 16, 40),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            if (active.kind == DirectoryKind.catalog ||
                active.kind == DirectoryKind.search) ...[
              CampusTextField(
                controller: input,
                label: tr(context, 'Поиск курсов', 'Search courses'),
                textInputAction: TextInputAction.search,
                onSubmitted: search,
                leading: IconButton(
                  tooltip: tr(context, 'Поиск', 'Search'),
                  icon: const Icon(Icons.search_rounded),
                  onPressed: () => search(input.text),
                ),
                trailing: active.kind != DirectoryKind.search
                    ? null
                    : IconButton(
                        tooltip: MaterialLocalizations.of(context)
                            .closeButtonLabel,
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          input.clear();
                          search('');
                        },
                      ),
              ),
              const SizedBox(height: 14),
            ],
            if (offline)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  tr(
                    context,
                    'Сохранённая копия. Не удалось обновить данные.',
                    'Showing a saved copy. Refresh failed.',
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            if (detail)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 16,
                  horizontal: 6,
                ),
                child: Text(title, style: theme.textTheme.headlineSmall),
              ),
            if (active.kind == DirectoryKind.course)
              if (courseReportUri(active.id) case final uri?)
                MoodleReport(uri: uri, title: title),
            if (paragraphs.isNotEmpty)
              SelectionArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    paragraphs.join('\n\n'),
                    style: theme.textTheme.bodyLarge?.copyWith(height: 1.55),
                  ),
                ),
              ),
            if (rows.isNotEmpty)
              DashboardCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final (i, row) in rows.indexed)
                      CampusListItem(
                        headline: row.title,
                        supportingText: row.subtitle.isEmpty
                            ? null
                            : row.subtitle,
                        leading: Icon(switch (row.kind) {
                          DirectoryKind.category => Icons.folder_outlined,
                          DirectoryKind.article => Icons.article_outlined,
                          _ => Icons.school_outlined,
                        }, color: theme.colorScheme.primary),
                        navigation: true,
                        showDivider: i < rows.length - 1,
                        onTap: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => UniversityDirectoryPage(item: row),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (busy)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CampusProgress.compact()),
              )
            else if (failed) ...[
              const SizedBox(height: 24),
              Text(
                tr(
                  context,
                  'Не удалось загрузить данные.',
                  'Could not load records.',
                ),
                textAlign: TextAlign.center,
              ),
              CampusButton.text(
                onPressed: () => load(append: rows.isNotEmpty),
                child: Text(tr(context, 'Повторить', 'Retry')),
              ),
            ] else if (more)
              CampusButton.text(
                onPressed: () => load(append: true),
                child: Text(tr(context, 'Загрузить ещё', 'Load more')),
              )
            else if (rows.isEmpty && paragraphs.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  detail
                      ? tr(
                          context,
                          'Описание не опубликовано.',
                          'No description published.',
                        )
                      : tr(context, 'Ничего не найдено', 'Nothing found'),
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
