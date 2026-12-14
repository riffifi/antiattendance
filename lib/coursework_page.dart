import 'moodle_report.dart';

import 'package:material_ui/material_ui.dart';
import 'package:html/parser.dart' show parseFragment;

import 'campus_design.dart';
import 'frontend/dashboard_card.dart';
import 'frontend/material_controls.dart';
import 'l10n.dart';
import 'pulse_api.dart';

class CourseworkPage extends StatefulWidget {
  const CourseworkPage({
    super.key,
    required this.api,
    required this.cookie,
    required this.student,
    required this.subject,
    required this.lesson,
    required this.log,
  });
  final PulseApi api;
  final String cookie, student, subject;
  final String? lesson;
  final CourseLog log;
  @override
  State<CourseworkPage> createState() => _CourseworkState();
}

class _CourseworkState extends State<CourseworkPage> {
  late Future<UpcomingLesson?> next;
  List<MoodleCourse> courses = [];
  CourseworkData? work;
  int index = 0;
  bool busy = false, failed = false, nextFailed = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({int? selected}) async {
    if (busy) return;
    final previous = courses.isEmpty ? null : courses[index].id;
    setState(() {
      busy = true;
      failed = false;
      work = null;
      if (selected == null) {
        nextFailed = false;
        next = widget.api
            .nextLesson(widget.cookie, widget.student, widget.log)
            .catchError((Object error) {
              nextFailed = true;
              return null;
            });
      } else {
        index = selected;
      }
    });
    try {
      if (selected == null) {
        final lesson = widget.lesson ?? (await next)?.id;
        if (!mounted) return;
        courses = lesson == null
            ? []
            : await widget.api.linkedCourses(widget.cookie, lesson);
        if (!mounted) return;
        if (courses.isEmpty && widget.lesson != null) {
          final fallback = (await next)?.id;
          if (!mounted) return;
          if (fallback != null && fallback != lesson) {
            courses = await widget.api.linkedCourses(widget.cookie, fallback);
          }
        }
        index = courses.indexWhere((c) => c.id == previous);
        if (index < 0) index = 0;
      }
      if (courses.isEmpty && nextFailed) {
        failed = true;
      }
      if (!mounted || courses.isEmpty) return;
      work = await widget.api.coursework(
        widget.cookie,
        widget.student,
        courses[index].id,
      );
    } catch (_) {
      failed = true;
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  String time(DateTime date) => MaterialLocalizations.of(
    context,
  ).formatTimeOfDay(TimeOfDay.fromDateTime(date), alwaysUse24HourFormat: true);
  String stamp(DateTime date) =>
      '${MaterialLocalizations.of(context).formatMediumDate(date)} · ${time(date)} MSK';
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final data = work;
    return CampusScaffold(
      scrollBehind: true,
      appBar: CampusAppBar(
        title: Text(tr(context, 'Задания СДО', 'Coursework')),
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
          padding: inset + const EdgeInsets.fromLTRB(16, 6, 16, 36),
          children: [
            Text(widget.subject, style: theme.textTheme.headlineSmall),
            if (widget.log.label.isNotEmpty) Text(widget.log.label),
            const SizedBox(height: 14),
            FutureBuilder(
              future: next,
              builder: (context, snapshot) {
                final upcoming = snapshot.data;
                if (upcoming == null ||
                    snapshot.connectionState != ConnectionState.done) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: DashboardCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          [
                            tr(context, 'Ближайшее занятие', 'Next class'),
                            upcoming.type,
                          ].where((s) => s.isNotEmpty).join(' · '),
                          style: theme.textTheme.labelLarge,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${stamp(upcoming.start)}${upcoming.end == null ? "" : " – ${time(upcoming.end!)}"}',
                          style: theme.textTheme.titleMedium,
                        ),
                        if (upcoming.teachers.isNotEmpty)
                          Text(upcoming.teachers),
                        if (upcoming.rooms.isNotEmpty) Text(upcoming.rooms),
                      ],
                    ),
                  ),
                );
              },
            ),
            if (courses.length > 1)
              AaPicker(
                label: tr(context, 'Курсы', 'Courses'),
                options: [
                  for (final c in courses) c.title.isEmpty ? c.id : c.title,
                ],
                selected: index,
                onChanged: busy ? null : (i) => load(selected: i),
              )
            else if (courses.isNotEmpty &&
                courses.first.title != widget.subject)
              Text(courses.first.title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            if (courses.isNotEmpty && reportUri(courses[index].url) != null)
              MoodleReport(
                key: ValueKey(courses[index].url),
                uri: reportUri(courses[index].url)!,
                title: courses[index].title.isEmpty
                    ? widget.subject
                    : courses[index].title,
              ),
            if (busy)
              const Center(child: CampusProgress.compact())
            else if (failed) ...[
              Text(
                tr(
                  context,
                  'Не удалось загрузить данные.',
                  'Could not load records.',
                ),
                textAlign: TextAlign.center,
              ),
              CampusButton.text(
                onPressed: () => load(),
                child: Text(tr(context, 'Повторить', 'Retry')),
              ),
            ] else if (data == null || data.tasks.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Text(switch (data?.state) {
                  null => tr(
                    context,
                    'У занятия нет связанного курса СДО.',
                    'No Moodle course is linked to this lesson.',
                  ),
                  CourseworkState.notEnrolled => tr(
                    context,
                    'Вы не записаны на этот курс.',
                    'You are not enrolled in this course.',
                  ),
                  CourseworkState.configuration => tr(
                    context,
                    'Задания курса не настроены в Пульсе.',
                    'Assignments are not configured in Pulse.',
                  ),
                  CourseworkState.missing => tr(
                    context,
                    'Для курса нет данных БРС.',
                    'No rating data for this course.',
                  ),
                  _ => tr(context, 'Нет записей', 'No records'),
                }, textAlign: TextAlign.center),
              )
            else
              for (final entry in data.tasks) CourseworkCard(t: entry),
          ],
        ),
      ),
    );
  }
}

class CourseworkCard extends StatelessWidget {
  const CourseworkCard({super.key, required this.t, this.subject = ''});
  final CourseworkTask t;
  final String subject;
  String points(double score) =>
      score.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  @override
  Widget build(BuildContext context) {
    String stamp(DateTime date) =>
        '${MaterialLocalizations.of(context).formatMediumDate(date)} · ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(date), alwaysUse24HourFormat: true)} MSK';
    final theme = Theme.of(context);
    final color = theme.colorScheme;
    final pending = t.submitted == null && t.score == null;
    final late =
        pending &&
        t.due != null &&
        t.due!.isBefore(DateTime.now().toUtc().add(const Duration(hours: 3)));
    final status = t.score != null
        ? '${points(t.score!)}${t.maximum == null ? "" : " / ${points(t.maximum!)}"}'
        : t.submitted != null
        ? tr(context, 'Сдано', 'Submitted')
        : late
        ? tr(context, 'Срок прошёл', 'Past due')
        : tr(context, 'Нет отметки', 'Not recorded');
    final feedback = parseFragment(t.feedback);
    for (final el in feedback.querySelectorAll('script,style')) {
      el.remove();
    }
    final text = feedback.text?.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DashboardCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (subject.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  subject,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: color.onSurfaceVariant,
                  ),
                ),
              ),
            Text(
              status,
              style: theme.textTheme.titleMedium?.copyWith(
                color: late ? color.error : color.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(t.title, style: theme.textTheme.titleLarge),
            if (t.score != null && (t.maximum ?? 0) > 0) ...[
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: (t.score! / t.maximum!).clamp(0, 1),
                minHeight: 6,
                borderRadius: BorderRadius.circular(4),
              ),
            ],
            for (final (icon, label) in [
              if (t.due case final date?)
                (
                  Icons.event_outlined,
                  '${tr(context, "Срок сдачи", "Due")} · ${stamp(date)}',
                ),
              if (t.submitted case final date?)
                (
                  Icons.task_alt,
                  '${tr(context, "Сдано", "Submitted")} · ${stamp(date)}',
                ),
              if (t.file.isNotEmpty) (Icons.attach_file, t.file),
              if (t.graded case final date?)
                (
                  Icons.grading,
                  '${tr(context, "Проверено", "Graded")} · ${stamp(date)}',
                ),
              if (t.grader.isNotEmpty) (Icons.person_outline, t.grader),
            ])
              Padding(
                padding: const EdgeInsets.only(top: 9),
                child: Row(
                  children: [
                    Icon(icon, size: 18, color: color.onSurfaceVariant),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(label, style: theme.textTheme.bodyMedium),
                    ),
                  ],
                ),
              ),
            if (text.isNotEmpty) ...[
              const Divider(height: 24),
              Text(
                tr(context, 'Комментарий преподавателя', 'Instructor feedback'),
                style: theme.textTheme.labelLarge,
              ),
              const SizedBox(height: 4),
              SelectableText(text),
            ],
          ],
        ),
      ),
    );
  }
}
