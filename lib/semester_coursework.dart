import 'package:material_ui/material_ui.dart';

import 'campus_design.dart';
import 'frontend/dashboard_card.dart';
import 'coursework_page.dart';
import 'frontend/material_controls.dart';
import 'l10n.dart';
import 'moodle_report.dart';
import 'pulse_api.dart';
import 'server_sessions.dart';
import 'student_access.dart';

typedef SemesterTask = ({String subject, CourseworkTask task});
typedef SemesterWork = ({
  List<SemesterTask> tasks,
  Map<Uri, String> reports,
  Set<String> failed,
  Set<String> unlinked,
});

bool pendingTask(CourseworkTask t) => t.score == null && t.submitted == null;

extension SemesterAssignments on PulseApi {
  Future<SemesterWork> semesterWork(
    String cookie,
    String student,
    StudyTerm term, {
    required bool Function() active,
    required void Function(int, int, SemesterWork) progress,
  }) async {
    final jobs = [
      for (final subject in term.subjects)
        for (final log in subject.logs) (title: subject.title, log: log),
    ];
    final failed = <String>{}, unlinked = <String>{};
    final tasks = <SemesterTask>[];
    final reports = <Uri, String>{};
    final courses = <String, Future<CourseworkData>>{};
    int cursor = 0, finished = 0;
    bool stopped = false;
    bool running() => !stopped && active();
    void failure(Object error, String subject) {
      if (error is PulseApiException &&
          (error.sessionExpired || error.unsupportedService)) {
        stopped = true;
        throw error;
      }
      failed.add(subject);
    }

    Future<void> worker() async {
      while (running() && cursor < jobs.length) {
        final job = jobs[cursor++];
        try {
          final visits = await classVisits(cookie, student, job.log);
          if (!running()) return;
          final linked = <String, MoodleCourse>{
            for (final c in visits.lessons.map((v) => v.course).nonNulls)
              c.id: c,
          };
          if (linked.isEmpty) {
            final lesson =
                visits.lessons
                    .where((l) => l.module.isNotEmpty)
                    .firstOrNull
                    ?.id ??
                visits.lessons.firstOrNull?.id;
            if (lesson != null) {
              for (final c in await linkedCourses(cookie, lesson)) {
                linked[c.id] = c;
              }
            }
            if (!running()) return;
            if (linked.isEmpty && job.log.year.isNotEmpty) {
              final next = await nextLesson(cookie, student, job.log);
              if (!running()) return;
              if (next != null && next.id != lesson) {
                for (final c in await linkedCourses(cookie, next.id)) {
                  linked[c.id] = c;
                }
              }
            }
          }
          if (linked.isEmpty) unlinked.add(job.title);
          for (final course in linked.values) {
            if (!running()) return;
            final report = reportUri(course.url);
            if (report != null) {
              reports[report] = course.title.trim().isEmpty
                  ? job.title
                  : course.title;
            }
            final first = !courses.containsKey(course.id);
            try {
              final data = await courses.putIfAbsent(
                course.id,
                () => coursework(cookie, student, course.id),
              );
              if (data.state != CourseworkState.available) {
                unlinked.add(job.title);
                continue;
              }
              if (first) {
                final title = course.title.trim().isEmpty
                    ? job.title
                    : course.title;
                tasks.addAll(data.tasks.map((t) => (subject: title, task: t)));
              }
            } catch (e) {
              failure(e, job.title);
            }
          }
        } catch (e) {
          failure(e, job.title);
        } finally {
          if (running()) {
            progress(++finished, jobs.length, (
              tasks: List.of(tasks),
              reports: Map.of(reports),
              failed: Set.of(failed),
              unlinked: Set.of(unlinked),
            ));
          }
        }
      }
    }

    // Limit concurrent requests, even for large semesters.
    await Future.wait([worker(), worker(), worker()], eagerError: true);
    return (tasks: tasks, reports: reports, failed: failed, unlinked: unlinked);
  }
}

class SemesterCourseworkPage extends StatefulWidget {
  const SemesterCourseworkPage({
    super.key,
    required this.server,
    required this.session,
    required this.onSession,
  });
  final SessionServerClient? server;
  final String? session;
  final ValueChanged<String?> onSession;
  @override
  State<SemesterCourseworkPage> createState() => _SemesterCourseworkState();
}

class _SemesterCourseworkState extends State<SemesterCourseworkPage> {
  late final api = PulseApi(server: widget.server);
  late final access = StudentAccess(
    linked: widget.server != null,
    session: widget.session,
    onSession: widget.onSession,
  );
  List<StudentRecord> students = [];
  List<StudyTerm> terms = [];
  int group = 0, term = 0;
  bool busy = false, error = false, pending = true;
  double? progress;
  int deadline = 0;
  SemesterWork? result;
  @override
  void initState() {
    super.initState();
    if (access.cookie != null) load();
  }

  @override
  void dispose() {
    api.close();
    super.dispose();
  }

  Future<void> load({int? student, int? semester}) async {
    final cookie = access.cookie;
    if (cookie == null || busy) return;
    final prior = students.isEmpty ? null : students[group].id;
    final number =
        semester ??
        (student == null && terms.isNotEmpty ? terms[term].number : null);
    setState(() {
      busy = true;
      error = false;
      result = null;
      progress = null;
      deadline = 0;
      if (student != null) {
        group = student;
        terms = [];
        term = 0;
      }
    });
    try {
      if (student == null && semester == null) {
        students = await api.students(cookie);
        group = students.indexWhere((s) => s.id == prior);
        if (group < 0) group = 0;
        terms = [];
        term = 0;
      }
      if (!mounted || students.isEmpty) return;
      final record = students[group];
      if (terms.isEmpty) {
        final plan = await api.studyPlan(cookie, record, includeScores: false);
        if (!mounted) return;
        terms = plan.terms;
        term = terms.indexWhere((t) => t.number == (number ?? plan.current));
      } else {
        term = terms.indexWhere((t) => t.number == number);
      }
      if (term < 0) term = 0;
      if (terms.isEmpty) return;
      setState(() {});
      result = await api.semesterWork(
        cookie,
        record.id,
        terms[term],
        active: () => mounted && cookie == access.cookie,
        progress: (done, total, partial) => setState(() {
          progress = done / total;
          result = partial;
        }),
      );
    } catch (e) {
      if (!mounted) return;
      error = !access.handle(e);
      if (!error) {
        students = [];
        terms = [];
        group = term = 0;
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final data = result;
    final all = data?.tasks ?? <SemesterTask>[];
    final now = DateTime.now().toUtc().add(const Duration(hours: 3));
    int bucket(CourseworkTask t) => !pendingTask(t)
        ? 3
        : t.due == null
        ? 2
        : t.due!.isBefore(now)
        ? 1
        : 0;
    final counts = List<int>.filled(4, 0);
    for (final item in all) {
      counts[bucket(item.task)]++;
    }
    final completed = counts[3];
    final shown =
        all
            .where(
              (item) =>
                  pendingTask(item.task) == pending &&
                  (!pending ||
                      deadline == 0 ||
                      bucket(item.task) == deadline - 1),
            )
            .toList()
          ..sort((a, b) {
            final group = bucket(a.task).compareTo(bucket(b.task));
            if (group != 0) return group;
            int date(CourseworkTask t) =>
                (pending ? t.due : t.graded ?? t.submitted)
                    ?.millisecondsSinceEpoch ??
                0;
            final order = pending && bucket(a.task) == 0
                ? date(a.task).compareTo(date(b.task))
                : date(b.task).compareTo(date(a.task));
            return order != 0 ? order : a.subject.compareTo(b.subject);
          });
    String heading(int index) => switch (index) {
      0 => tr(context, 'Ближайшие сроки', 'Upcoming deadlines'),
      1 => tr(context, 'Срок прошёл', 'Past due'),
      _ => tr(context, 'Без срока сдачи', 'With no due date'),
    };
    return CampusScaffold(
      scrollBehind: true,
      appBar: CampusAppBar(
        title: Text(tr(context, 'Задания СДО', 'Coursework')),
        actions: [
          IconButton(
            tooltip: tr(context, 'Обновить', 'Refresh'),
            icon: const Icon(Icons.refresh_rounded),
            onPressed: busy || access.needsAction ? null : () => load(),
          ),
        ],
      ),
      body: TopBarScroll(
        builder: (inset) => ListView(
          padding: inset + const EdgeInsets.fromLTRB(16, 6, 16, 36),
          children: [
            if (students.length > 1)
              AaPicker(
                label: tr(context, 'Группа', 'Group'),
                options: [
                  for (final (i, s) in students.indexed)
                    s.label.isEmpty ? '№ ${i + 1}' : s.label,
                ],
                selected: group,
                onChanged: busy ? null : (i) => load(student: i),
              ),
            if (terms.isNotEmpty)
              AaPicker(
                label: tr(context, 'Семестр', 'Semester'),
                options: [
                  for (final t in terms)
                    '${tr(context, "Семестр", "Semester")} ${t.number}',
                ],
                selected: term,
                onChanged: busy ? null : (i) => load(semester: terms[i].number),
              ),
            const SizedBox(height: 12),
            if (busy && all.isEmpty)
              DashboardCard(
                child: Column(
                  children: [
                    Icon(
                      Icons.assignment_outlined,
                      size: 40,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      tr(context, 'Проверяем задания', 'Checking coursework'),
                      style: theme.textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    if (progress == null)
                      const StudentServiceProgress()
                    else
                      LinearProgressIndicator(value: progress),
                  ],
                ),
              ),
            if (busy && all.isNotEmpty)
              LinearProgressIndicator(value: progress),
            if (error || access.needsAction)
              StudentAccessCard(access: access, reload: () => load())
            else ...[
              if (!busy && data != null && data.failed.isNotEmpty) ...[
                Text(
                  tr(
                    context,
                    'Не удалось проверить предметы',
                    'Could not check these subjects',
                  ),
                  style: theme.textTheme.titleMedium,
                ),
                Text(data.failed.join(' · ')),
                CampusButton.text(
                  onPressed: () => load(),
                  child: Text(tr(context, 'Повторить', 'Retry')),
                ),
              ],
              if (data != null && data.reports.isNotEmpty)
                ExpansionTile(
                  leading: const Icon(Icons.school_outlined),
                  tilePadding: EdgeInsets.zero,
                  title: Text('${tr(context, "Оценки", "Grades")} · Moodle'),
                  initiallyExpanded: !busy && all.isEmpty,
                  children: [
                    for (final entry
                        in (data.reports.entries.toList()
                          ..sort((a, b) => a.value.compareTo(b.value))))
                      MoodleReport(
                        key: ValueKey(entry.key),
                        uri: entry.key,
                        course: entry.value,
                      ),
                  ],
                ),
              if (all.isNotEmpty) ...[
                DashboardCard(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          SizedBox.square(
                            dimension: 56,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Positioned.fill(
                                  child: CircularProgressIndicator(
                                    value: completed / all.length,
                                    backgroundColor: theme
                                        .colorScheme
                                        .surfaceContainerHighest,
                                    strokeCap: StrokeCap.round,
                                    strokeWidth: 5,
                                  ),
                                ),
                                Icon(
                                  completed == all.length
                                      ? Icons.task_alt_rounded
                                      : Icons.assignment_outlined,
                                  color: theme.colorScheme.primary,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 18),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$completed / ${all.length}',
                                  style: theme.textTheme.headlineSmall,
                                ),
                                Text(
                                  tr(
                                    context,
                                    'Сдано или проверено',
                                    'Submitted or graded',
                                  ),
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      AaSegments<bool>(
                        options: const [true, false],
                        value: pending,
                        labelFor: (p) =>
                            '${p ? tr(context, "К сдаче", "To do") : tr(context, "Завершено", "Completed")} · ${all.where((v) => pendingTask(v.task) == p).length}',
                        onChanged: (v) => setState(() => pending = v),
                      ),
                      if (!busy &&
                          pending &&
                          counts.where((n) => n > 0).length > 1) ...[
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: AaPicker(
                            label: tr(context, 'Все сроки', 'All deadlines'),
                            options: [
                              tr(context, 'Все сроки', 'All deadlines'),
                              for (int i = 0; i < 3; i++)
                                '${heading(i)} · ${counts[i]}',
                            ],
                            selected: deadline,
                            onChanged: (index) =>
                                setState(() => deadline = index),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              if (!busy &&
                  shown.isEmpty &&
                  (data == null || data.failed.isEmpty || all.isNotEmpty))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 42),
                  child: Text(
                    all.isEmpty
                        ? tr(
                            context,
                            'Нет связанных заданий',
                            'No linked coursework found',
                          )
                        : pending
                        ? tr(
                            context,
                            'Нет заданий к сдаче',
                            'No pending assignments',
                          )
                        : tr(
                            context,
                            'Нет сданных или проверенных заданий',
                            'No graded or submitted assignments',
                          ),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              for (final (i, row) in shown.indexed) ...[
                if (pending &&
                    (i == 0 || bucket(row.task) != bucket(shown[i - 1].task)))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Text(
                      heading(bucket(row.task)),
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                if (!pending && i == 0) const SizedBox(height: 14),
                CourseworkCard(t: row.task, subject: row.subject),
              ],
              if (!busy && data != null && data.unlinked.isNotEmpty)
                ExpansionTile(
                  leading: const Icon(Icons.link_off_rounded),
                  title: Text(
                    '${tr(context, "Нет доступных заданий по предметам", "Coursework unavailable for")} · ${data.unlinked.length}',
                  ),
                  children: [
                    for (final name in data.unlinked)
                      ListTile(title: Text(name)),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }
}
