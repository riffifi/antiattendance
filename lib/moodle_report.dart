import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart' show MethodChannel, PlatformException;
import 'package:http/http.dart' as http;

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:html/parser.dart' show parseFragment;
import 'package:material_ui/material_ui.dart';

import 'campus_design.dart';
import 'l10n.dart';
import 'frontend/dashboard_card.dart';

part 'moodle_overview.dart';
part 'moodle_content.dart';
part 'moodle_file.dart';

const _host = 'online-edu.mirea.ru';
bool _trusted(Uri u) =>
    u.scheme == 'https' &&
    u.userInfo.isEmpty &&
    !u.hasPort &&
    {_host, 'sso.mirea.ru'}.contains(u.host);

Uri? reportUri(String course) {
  final u = Uri.tryParse(course);
  if (u == null ||
      !_trusted(u) ||
      u.host != _host ||
      u.path != '/course/view.php') {
    return null;
  }
  final id = u.queryParameters['id'] ?? '';
  return courseReportUri(id);
}

Uri? courseReportUri(String id) {
  if (!RegExp(r'^[1-9]\d*$').hasMatch(id)) return null;
  return Uri.https(_host, '/grade/report/user/index.php', {'id': id});
}

double? controlPercent(String table) {
  for (final row in parseFragment(
    table,
    container: 'tbody',
  ).querySelectorAll('tr')) {
    final name = row
        .querySelector('.column-itemname, th')
        ?.text
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (name == null ||
        !RegExp(r'(^|\s)процент выполнения тк$').hasMatch(name)) {
      continue;
    }
    for (final selector in ['.column-grade', '.column-percentage']) {
      final value = row
          .querySelector(selector)
          ?.text
          .trim()
          .replaceAll(',', '.');
      if (value == null || !RegExp(r'^\d+(\.\d+)?\s*%?$').hasMatch(value)) {
        continue;
      }
      final n = double.tryParse(value.replaceAll('%', '').trim());
      if (n != null && n >= 0 && n <= 100) return n;
    }
  }
  return null;
}

typedef MoodleMark = ({
  String name,
  String grade,
  String range,
  String percentage,
  String feedback,
});

List<MoodleMark> moodleMarks(String table) {
  final marks = <MoodleMark>[];
  for (final row in parseFragment(
    table,
    container: 'tbody',
  ).querySelectorAll('tr')) {
    for (final hidden in row.querySelectorAll(
      '[hidden],.accesshide,.sr-only,.visually-hidden,script,style',
    )) {
      hidden.remove();
    }
    String cell(String selector) =>
        row
            .querySelector(selector)
            ?.text
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim() ??
        '';
    final name = cell('.column-itemname, th');
    if (name.isEmpty ||
        row.querySelector('.column-grade,.column-percentage') == null) {
      continue;
    }
    marks.add((
      name: name,
      grade: cell('.column-grade'),
      range: cell('.column-range'),
      percentage: cell('.column-percentage'),
      feedback: cell('.column-feedback'),
    ));
  }
  return marks;
}

class MoodleReport extends StatelessWidget {
  const MoodleReport({super.key, required this.uri, this.course, this.title});
  final Uri uri;
  final String? course, title;
  @override
  Widget build(BuildContext context) {
    final label =
        course ??
        tr(context, 'Процент выполнения ТК', 'Current assessment completion');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: course == null ? const Text('Moodle') : null,
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => Navigator.push<void>(
        context,
        MaterialPageRoute(builder: (_) => _ReadReport(uri, title ?? label)),
      ),
    );
  }
}

class MoodleGradebook extends StatelessWidget {
  const MoodleGradebook({
    super.key,
    required this.marks,
    required this.percent,
    required this.title,
  });
  final List<MoodleMark> marks;
  final double? percent;
  final String title;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), color = theme.colorScheme;
    return TopBarScroll(
      builder: (inset) => ListView.builder(
        padding: inset + const EdgeInsets.fromLTRB(18, 8, 18, 40),
        itemCount: marks.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: theme.textTheme.headlineSmall),
                const SizedBox(height: 16),
                if (percent case final n?)
                  DashboardCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          tr(
                            context,
                            'Процент выполнения ТК',
                            'Current assessment completion',
                          ),
                          style: theme.textTheme.titleMedium,
                        ),
                        Text(
                          '${n.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}%',
                          style: theme.textTheme.displaySmall?.copyWith(
                            color: color.primary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        LinearProgressIndicator(
                          value: n / 100,
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ],
                    ),
                  )
                else
                  Text(
                    tr(
                      context,
                      'В отчёте Moodle нет оценки ТК.',
                      'No current assessment grade in the Moodle report.',
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: color.onSurfaceVariant,
                    ),
                  ),
                const SizedBox(height: 16),
              ],
            );
          }
          final m = marks[index - 1];
          final details = [
            if (m.range.isNotEmpty) m.range,
            if (m.percentage.isNotEmpty && m.percentage != m.grade)
              m.percentage,
          ];
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(m.name, style: theme.textTheme.titleMedium),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  children: [
                    Text(
                      m.grade.isEmpty ? '—' : m.grade,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: color.primary,
                      ),
                    ),
                    if (details.isNotEmpty)
                      Text(
                        details.join(' · '),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: color.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
                if (m.feedback.isNotEmpty && m.feedback != '-')
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: SelectableText(m.feedback),
                  ),
                const Divider(height: 22),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ReadReport extends StatefulWidget {
  const _ReadReport(this.uri, this.label);
  final Uri uri;
  final String label;
  @override
  State<_ReadReport> createState() => _ReadState();
}

class _ReadState extends State<_ReadReport> {
  bool login = false, failed = false, done = false;
  Timer? timer;
  List<MoodleMark> marks = const [];
  double? percent;
  bool get contents => widget.uri.path.startsWith('/course/');
  bool get activity => widget.uri.path.startsWith('/mod/');
  List<CourseSection> sections = const [];
  List<String> blocks = const [];
  List<Uri> files = const [];
  bool get overview => widget.uri == _overviewUri;
  List<MoodleTotal> totals = const [];
  int attempt = 0;
  void reload() {
    timer?.cancel();
    setState(() {
      attempt++;
      failed = false;
      login = false;
      done = false;
      marks = const [];
      percent = null;
      totals = const [];
    });
    timer = Timer(const Duration(seconds: 45), fail);
  }

  void fail() {
    if (mounted && !done) setState(() => failed = true);
  }

  @override
  void initState() {
    super.initState();
    timer = Timer(const Duration(seconds: 45), fail);
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CampusScaffold(
    scrollBehind: done,
    appBar: CampusAppBar(
      title: Text(
        contents || activity
            ? tr(context, 'Материалы курса', 'Course content')
            : overview
            ? widget.label
            : '${tr(context, "Оценки", "Grades")} · Moodle',
      ),
      actions: [
        if (courseContentUri(widget.uri) case final uri?)
          IconButton(
            tooltip: tr(context, 'Материалы курса', 'Course content'),
            icon: const Icon(Icons.menu_book_rounded),
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(builder: (_) => _ReadReport(uri, widget.label)),
            ),
          ),
        if (done || failed)
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: tr(context, 'Обновить', 'Refresh'),
            onPressed: reload,
          ),
      ],
    ),
    body: done
        ? contents
              ? CourseContents(title: widget.label, sections: sections)
              : activity
              ? _ActivityText(widget.label, blocks, files)
              : overview
              ? MoodleOverview(courses: totals)
              : MoodleGradebook(
                  marks: marks,
                  percent: percent,
                  title: widget.label,
                )
        : failed
        ? Center(
            child: Text(
              tr(
                context,
                'Не удалось загрузить данные.',
                'Could not load records.',
              ),
            ),
          )
        : Stack(
            children: [
              Positioned.fill(
                child: InAppWebView(
                  key: ValueKey(attempt),
                  initialUrlRequest: URLRequest(
                    url: WebUri(widget.uri.toString()),
                  ),
                  initialSettings: InAppWebViewSettings(
                    useShouldOverrideUrlLoading: true,
                    allowFileAccess: false,
                    allowContentAccess: false,
                  ),
                  shouldOverrideUrlLoading: (_, a) async {
                    final u = a.request.url;
                    if (u != null && _trusted(u)) {
                      return NavigationActionPolicy.ALLOW;
                    }
                    if (a.isForMainFrame == true) fail();
                    return NavigationActionPolicy.CANCEL;
                  },
                  onReceivedError: (_, r, e) {
                    if (r.isForMainFrame == true) fail();
                  },
                  onReceivedHttpError: (_, r, e) {
                    if (r.isForMainFrame == true) fail();
                  },
                  onLoadStart: (_, u) {
                    if (mounted && !done) {
                      timer?.cancel();
                      timer = Timer(const Duration(seconds: 45), fail);
                      setState(() => login = false);
                    }
                  },
                  onLoadStop: (c, u) async {
                    if (!mounted || !context.mounted || done || failed) return;
                    if (u == null || !_trusted(u)) {
                      fail();
                      return;
                    }
                    if (u.host == 'sso.mirea.ru' ||
                        u.path.startsWith('/login/') ||
                        u.path.startsWith('/auth/')) {
                      timer?.cancel();
                      setState(() => login = true);
                      return;
                    }
                    if (u.host != _host ||
                        u.path != widget.uri.path ||
                        u.queryParameters['id'] !=
                            widget.uri.queryParameters['id']) {
                      fail();
                      return;
                    }
                    try {
                      if (contents || activity) {
                        final raw = await c.evaluateJavascript(
                          source: contents ? _sectionsScript : _activityScript,
                        );
                        if (!mounted || done || failed) return;
                        if (contents) {
                          sections = courseSections(raw);
                        } else {
                          if (raw is! Map ||
                              raw["blocks"] is! List ||
                              raw["files"] is! List) {
                            fail();
                            return;
                          }
                          blocks = List<String>.from(raw["blocks"] as List);
                          files = activityFiles(raw['files'] as List);
                          if (blocks.isEmpty && files.isEmpty) {
                            fail();
                            return;
                          }
                        }
                        timer?.cancel();
                        setState(() => done = true);
                        return;
                      }
                      if (overview) {
                        final raw = await c.evaluateJavascript(
                          source: _overviewScript,
                        );
                        if (!mounted || done || failed) return;
                        final rows = moodleTotals(raw);
                        timer?.cancel();
                        setState(() {
                          totals = rows;
                          done = true;
                        });
                        return;
                      }
                      final html = await c.evaluateJavascript(
                        source: r"""Array.from(document.querySelectorAll('table tr')).filter(r=>r.getClientRects().length && r.querySelector('.column-grade,.column-percentage') && !r.querySelector('th.column-grade')).map(r=>{
 const tr=document.createElement('tr');
 for(const cell of r.cells){
 if(!cell.getClientRects().length)continue;
 const td=document.createElement(cell.localName);
 td.className=cell.className;
 td.textContent=cell.innerText;
 tr.appendChild(td);
 }
 return tr.outerHTML;
 }).join('')""",
                      );
                      if (!mounted || !context.mounted || done || failed) {
                        return;
                      }
                      if (html is! String) {
                        fail();
                        return;
                      }
                      final result = moodleMarks(html);
                      if (result.isEmpty) {
                        fail();
                        return;
                      }
                      timer?.cancel();
                      setState(() {
                        done = true;
                        marks = result;
                        percent = controlPercent(html);
                      });
                    } catch (_) {
                      fail();
                    }
                  },
                ),
              ),
              if (!login)
                Positioned.fill(
                  child: ColoredBox(
                    color: Theme.of(context).colorScheme.surface,
                    child: const Center(child: CampusProgress.compact()),
                  ),
                ),
            ],
          ),
  );
}
