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
import 'frontend/flclashx/chip.dart';
import 'frontend/material_controls.dart';

part 'moodle_overview.dart';
part 'moodle_content.dart';
part 'moodle_file.dart';
part 'moodle_forum.dart';
part 'moodle_design.dart';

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
        !RegExp(r'(^|\s)(?:процент|%) выполнения тк$').hasMatch(name)) {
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
    return TopBarScroll(
      builder: (inset) => ListView.builder(
        padding: inset + const EdgeInsets.fromLTRB(16, 6, 16, 36),
        itemCount: marks.length + 1,
        itemBuilder: (context, index) => index == 0
            ? _GradeSummary(title, percent, marks)
            : _MarkTile(marks[index - 1]),
      ),
    );
  }
}

class _ReadReport extends StatefulWidget {
  const _ReadReport(
    this.uri,
    this.label, {
    super.key,
    this.catalogBuilder,
    this.onGrade,
    this.batch = false,
  });
  final ValueChanged<double?>? onGrade;
  final bool batch;
  final WidgetBuilder? catalogBuilder;
  final Uri uri;
  final String label;
  @override
  State<_ReadReport> createState() => _ReadState();
}

class _ReadState extends State<_ReadReport> {
  late Uri active = widget.uri;
  Uri? get report => active.path == '/course/view.php'
      ? courseReportUri(active.queryParameters['id'] ?? '')
      : courseContentUri(active) == null
      ? null
      : active;
  InAppWebViewController? welcome;
  bool authenticating = false;
  bool login = false, failed = false, done = false;
  Timer? timer;
  List<MoodleMark> marks = const [];
  double? percent;
  bool get contents => active.path.startsWith('/course/');
  bool get forum => active.path.startsWith('/mod/forum/');
  ForumPage? discussion;
  int page = 0;
  Uri get requestUri => page == 0
      ? active
      : active.replace(
          queryParameters: {...active.queryParameters, 'page': '$page'},
        );
  bool get activity => active.path.startsWith('/mod/');
  List<CourseSection> sections = const [];
  List<String> blocks = const [];
  List<(String, String)> fields = const [];
  List<Uri> files = const [];
  bool get overview => active == _overviewUri;
  List<MoodleTotal> totals = const [];
  int attempt = 0;
  void reload() {
    timer?.cancel();
    setState(() {
      attempt++;
      welcome = null;
      authenticating = false;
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
  Widget build(BuildContext context) => widget.batch
      ? _body(context)
      : CampusScaffold(
          scrollBehind: done && report == null,
          appBar: CampusAppBar(
            title: Text(
              forum
                  ? tr(context, "Форум", "Forum")
                  : contents || activity
                  ? tr(context, 'Материалы курса', 'Course content')
                  : overview
                  ? widget.label
                  : '${tr(context, "Оценки", "Grades")} · Moodle',
            ),
            actions: [
              if (widget.catalogBuilder case final catalog?)
                IconButton(
                  tooltip: tr(context, 'Каталог', 'Catalog'),
                  icon: const Icon(Icons.library_books_outlined),
                  onPressed: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(builder: catalog),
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
          body: report == null
              ? _body(context)
              : Column(
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: AaSegments<bool>(
                        options: const [true, false],
                        value: contents,
                        labelFor: (c) => c
                            ? tr(context, 'Материалы', 'Materials')
                            : tr(context, 'Оценки', 'Grades'),
                        onChanged: done || failed
                            ? (c) {
                                if (c == contents) return;
                                active = c
                                    ? courseContentUri(report!)!
                                    : report!;
                                reload();
                              }
                            : null,
                      ),
                    ),
                    Expanded(
                      child: MediaQuery.removePadding(
                        context: context,
                        removeTop: true,
                        child: _body(context),
                      ),
                    ),
                  ],
                ),
        );
  Widget _body(BuildContext context) => done
      ? forum
            ? MoodleForum(
                title: widget.label,
                data: discussion!,
                page: page,
                onPage: (p) {
                  page = p;
                  reload();
                },
              )
            : contents
            ? CourseContents(title: widget.label, sections: sections)
            : activity
            ? _ActivityText(widget.label, blocks, files, fields, active.path)
            : overview
            ? MoodleOverview(courses: totals)
            : MoodleGradebook(
                marks: marks,
                percent: percent,
                title: widget.label,
              )
      : failed
      ? Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tr(
                  context,
                  'Не удалось загрузить данные.',
                  'Could not load records.',
                ),
              ),
              if (widget.batch)
                CampusButton.text(
                  onPressed: reload,
                  child: Text(tr(context, 'Повторить', 'Retry')),
                ),
            ],
          ),
        )
      : Stack(
          children: [
            Positioned.fill(
              child: InAppWebView(
                key: ValueKey(attempt),
                initialUrlRequest: URLRequest(
                  url: WebUri(requestUri.toString()),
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
                    setState(() {
                      login = false;
                      welcome = null;
                    });
                  }
                },
                onLoadStop: (c, u) async {
                  if (!mounted || !context.mounted || done || failed) return;
                  if (u == null || !_trusted(u)) {
                    fail();
                    return;
                  }
                  if (u.host == _host &&
                      u.path == '/login/index.php' &&
                      !authenticating) {
                    timer?.cancel();
                    setState(() => welcome = c);
                    return;
                  }
                  if (authenticating &&
                      u.host == _host &&
                      [
                        '/',
                        '/my/',
                        '/my/index.php',
                        '/my/courses.php',
                      ].contains(u.path)) {
                    authenticating = false;
                    await c.loadUrl(
                      urlRequest: URLRequest(
                        url: WebUri(requestUri.toString()),
                      ),
                    );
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
                      u.path != active.path ||
                      u.queryParameters['d'] != active.queryParameters['d'] ||
                      (forum &&
                          (u.queryParameters['page'] ?? '0') != '$page') ||
                      u.queryParameters['id'] != active.queryParameters['id']) {
                    fail();
                    return;
                  }
                  try {
                    if (forum) {
                      final raw = await c.evaluateJavascript(
                        source: _forumScript,
                      );
                      if (!mounted || done || failed) return;
                      final parsed = forumPage(raw, active);
                      timer?.cancel();
                      setState(() {
                        discussion = parsed;
                        done = true;
                      });
                      return;
                    }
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
                        fields = [
                          for (final entry
                              in (raw['fields'] as List? ?? const []))
                            if (entry case [String k, String v]) (k, v),
                        ];
                        if (blocks.isEmpty && files.isEmpty && fields.isEmpty) {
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
                    widget.onGrade?.call(percent);
                  } catch (_) {
                    fail();
                  }
                },
              ),
            ),
            if (welcome case final controller?)
              Positioned.fill(
                child: MoodleWelcome(
                  signIn: () async {
                    setState(() {
                      authenticating = true;
                      welcome = null;
                    });
                    timer = Timer(const Duration(seconds: 45), fail);
                    try {
                      await controller.loadUrl(
                        urlRequest: URLRequest(
                          url: WebUri(
                            'https://online-edu.mirea.ru/auth/oidc/?source=loginpage',
                          ),
                        ),
                      );
                    } catch (_) {
                      fail();
                    }
                  },
                  catalog: widget.catalogBuilder == null
                      ? null
                      : () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(builder: widget.catalogBuilder!),
                        ),
                ),
              )
            else if (!login)
              Positioned.fill(
                child: ColoredBox(
                  color: Theme.of(context).colorScheme.surface,
                  child: const Center(child: CampusProgress.compact()),
                ),
              ),
          ],
        );
}
