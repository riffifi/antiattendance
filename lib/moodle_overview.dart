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

class MoodleOverviewLink extends StatelessWidget {
  const MoodleOverviewLink({super.key});
  @override
  Widget build(BuildContext context) {
    final title = tr(context, 'Мои курсы', 'My courses');
    return DashboardCard(
      padding: EdgeInsets.zero,
      child: ListTile(
        leading: Icon(
          Icons.school_outlined,
          color: Theme.of(context).colorScheme.primary,
        ),
        title: Text(title),
        subtitle: Text('${tr(context, "Оценки", "Grades")} · Moodle'),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => Navigator.push<void>(
          context,
          MaterialPageRoute(builder: (_) => _ReadReport(_overviewUri, title)),
        ),
      ),
    );
  }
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
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final matches = widget.courses
        .where((c) => c.title.toLowerCase().contains(query))
        .toList();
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
            const SizedBox(height: 14),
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
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: DashboardCard(
                padding: EdgeInsets.zero,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  title: Text(course.title, style: theme.textTheme.titleMedium),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(
                      spacing: 16,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          course.grade.isEmpty ? '—' : course.grade,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        if (course.rank.isNotEmpty && course.rank != '-')
                          Text(
                            '${tr(context, "Место", "Rank")} · ${course.rank}',
                          ),
                      ],
                    ),
                  ),
                  trailing: course.report == null
                      ? null
                      : const Icon(Icons.chevron_right_rounded),
                  onTap: course.report == null
                      ? null
                      : () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                _ReadReport(course.report!, course.title),
                          ),
                        ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
