part of 'moodle_report.dart';

final _overviewUri = Uri.https(_host, '/grade/report/overview/index.php');

typedef MoodleTotal = ({String title, String grade, String rank, Uri? report});

// Read only visible student rows. Keep teacher tables and account links out.
const _overviewScript = r"""
(()=>{
 const table=document.querySelector('#overview-grade');
 if(!table)return null;
 return Array.from(table.querySelectorAll('tbody tr')).filter(row=>
    row.getClientRects().length && row.cells.length>=2
 ).map(row=>{
   const text=i=>row.cells[i]?.getClientRects().length?row.cells[i].innerText.trim():'';
   const link=row.cells[0].querySelector('a[href]');
   return [text(0),text(1),text(2),link?.href||''];
 });
})()
""";

List<MoodleTotal> moodleTotals(Object? rows) {
  if (rows is! List) throw const FormatException();
  final result = <MoodleTotal>[];
  for (final row in rows) {
    if (row is! List || row.length != 4 || !row.every((v) => v is String)) {
      throw const FormatException();
    }
    final [title, grade, rank, href] = row
        .cast<String>()
        .map((s) => s.trim())
        .toList();
    if (title.isEmpty) continue;
    final link = Uri.tryParse(href);
    Uri? report;
    if (link != null &&
        _trusted(link) &&
        link.host == _host &&
        (link.path == '/grade/report/user/index.php' ||
            (link.path == '/course/user.php' &&
                link.queryParameters['mode'] == 'grade'))) {
      // Always use the current Moodle user, even when a link includes a user ID.
      report = courseReportUri(link.queryParameters['id'] ?? '');
    }
    result.add((title: title, grade: grade, rank: rank, report: report));
  }
  return result;
}

class MoodleHome extends StatelessWidget {
  const MoodleHome({super.key, required this.catalogBuilder});
  final WidgetBuilder catalogBuilder;
  @override
  Widget build(BuildContext context) => _ReadReport(
    _overviewUri,
    tr(context, 'Мои курсы', 'My courses'),
    catalogBuilder: catalogBuilder,
  );
}

class MoodleOverview extends StatefulWidget {
  const MoodleOverview({super.key, required this.courses});
  final List<MoodleTotal> courses;
  @override
  State<MoodleOverview> createState() => _OverviewState();
}

class _OverviewState extends State<MoodleOverview> {
  final input = TextEditingController();
  String query = '';
  final scores = <Uri, double?>{};
  void record(Uri uri, double? value) {
    if (mounted) setState(() => scores[uri] = value);
  }

  @override
  void didUpdateWidget(MoodleOverview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.courses, widget.courses)) scores.clear();
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final matches = widget.courses
        .where((c) => c.title.toLowerCase().contains(query))
        .toList();
    final reports = {
      for (final course in matches) ?course.report: course.title,
    };
    return TopBarScroll(
      builder: (inset) => ListView(
        padding: inset + const EdgeInsets.fromLTRB(16, 6, 16, 36),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          if (widget.courses.isNotEmpty) ...[
            CampusTextField(
              controller: input,
              label: tr(context, 'Поиск курсов', 'Search courses'),
              leading: const Icon(Icons.search_rounded),
              textInputAction: TextInputAction.search,
              onChanged: (text) =>
                  setState(() => query = text.trim().toLowerCase()),
              trailing: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: MaterialLocalizations.of(context)
                          .closeButtonLabel,
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        input.clear();
                        setState(() => query = '');
                      },
                    ),
            ),
            if (reports.isNotEmpty)
              CampusButton.text(
                onPressed: () {
                  FocusScope.of(context).unfocus();
                  Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => MoodleControlCheck(
                        courses: reports.entries.toList(),
                        onResult: record,
                        reader: (entry, accept) => _ReadReport(
                          entry.key,
                          entry.value,
                          key: ValueKey(entry.key),
                          batch: true,
                          onGrade: accept,
                        ),
                      ),
                    ),
                  );
                },
                child: Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    const Icon(Icons.donut_large_rounded, size: 19),
                    Text(
                      '${tr(context, "Проверить ТК", "Check assessment progress")} · ${reports.length}',
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
          ],
          if (matches.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 50),
              child: Text(
                query.isEmpty
                    ? tr(context, 'Нет записей', 'No records')
                    : tr(context, 'Ничего не найдено', 'No matches found'),
                textAlign: TextAlign.center,
              ),
            ),
          for (final course in matches)
            _CourseTile(
              course,
              widget.courses.indexOf(course),
              scores.containsKey(course.report),
              scores[course.report],
              (n) {
                if (course.report != null) record(course.report!, n);
              },
            ),
        ],
      ),
    );
  }
}

class MoodleControlBar extends StatelessWidget {
  const MoodleControlBar({
    super.key,
    required this.percent,
    required this.color,
  });
  final double? percent;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final n = percent;
    final value = n == null
        ? tr(context, 'Нет данных ТК', 'No assessment data')
        : '${n.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}%';
    return Padding(
      padding: const EdgeInsets.fromLTRB(17, 12, 17, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            children: [
              if (n != null)
                Text(
                  tr(
                    context,
                    'Процент выполнения ТК',
                    'Current assessment completion',
                  ),
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              Text(value, style: Theme.of(context).textTheme.titleSmall),
            ],
          ),
          if (n != null) ...[
            const SizedBox(height: 7),
            LinearProgressIndicator(
              value: n / 100,
              color: color,
              minHeight: 7,
              borderRadius: BorderRadius.circular(8),
            ),
          ],
        ],
      ),
    );
  }
}

class MoodleControlCheck extends StatefulWidget {
  const MoodleControlCheck({
    super.key,
    required this.courses,
    required this.onResult,
    required this.reader,
  });
  final List<MapEntry<Uri, String>> courses;
  final void Function(Uri, double?) onResult;
  final Widget Function(MapEntry<Uri, String>, ValueChanged<double?>) reader;
  @override
  State<MoodleControlCheck> createState() => _ControlCheckState();
}

class _ControlCheckState extends State<MoodleControlCheck> {
  int index = 0;
  bool closing = false;
  void close() {
    closing = true;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.courses[index];
    final total = widget.courses.length;
    void advance() {
      if (index + 1 == total) {
        close();
      } else {
        setState(() => index++);
      }
    }

    return CampusScaffold(
      appBar: CampusAppBar(
        title: Text(
          tr(context, 'Процент выполнения ТК', 'Current assessment completion'),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: DashboardCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${index + 1} / $total',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      current.value,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 14),
                    LinearProgressIndicator(value: index / total),
                  ],
                ),
              ),
            ),
            Expanded(
              child: widget.reader(current, (value) {
                if (!mounted ||
                    closing ||
                    !ModalRoute.of(context)!.isCurrent ||
                    current.key != widget.courses[index].key) {
                  return;
                }
                widget.onResult(current.key, value);
                advance();
              }),
            ),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                CampusButton.text(
                  onPressed: advance,
                  child: Text(tr(context, 'Пропустить', 'Skip')),
                ),
                CampusButton.text(
                  onPressed: close,
                  child: Text(tr(context, 'Отмена', 'Cancel')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
