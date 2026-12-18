import 'academic_cache.dart';
import 'coursework_page.dart';
import 'grade_progress.dart';

import 'package:material_ui/material_ui.dart';

import 'campus_design.dart';
import 'frontend/dashboard_card.dart';
import 'frontend/flclashx/icons/app_glyphs.dart';
import 'frontend/flclashx/icons/glyph_icon.dart';
import 'frontend/material_controls.dart';
import 'frontend/page_layout.dart';
import 'l10n.dart';
import 'pulse_api.dart';

String _status(BuildContext context, VisitStatus status) => switch (status) {
  VisitStatus.present => tr(context, 'Присутствие', 'Present'),
  VisitStatus.absent => tr(context, 'Пропуск', 'Absent'),
  VisitStatus.excused => tr(context, 'Уважительная причина', 'Excused'),
  VisitStatus.unknown => tr(context, 'Нет отметки', 'Not recorded'),
};

Future<void> openCourse(
  BuildContext context, {
  required PulseApi api,
  required String cookie,
  required String student,
  required String subject,
  required List<Rating> ratings,
  required bool official,
  required CourseLog log,
  bool offline = false,
}) {
  final cache = cookie == PulseApi.linkedSession && api.server != null
      ? AcademicCache(api.server!.base)
      : null;
  final owner = cache?.scope;
  final id = VisitCache.journal(student, log);
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => _VisitPage(
        subject: subject,
        ratings: ratings
            .where((r) => r.year == log.year && r.termPart == log.part)
            .toList(),
        official: official,
        log: log,
        offline: offline,
        load: (savedOnly) async {
          if (owner == null) {
            return (
              data: await api.classVisits(cookie, student, log),
              stamp: null,
            );
          }
          if (owner != cache!.scope) throw StateError('Account changed');
          if (!savedOnly) {
            try {
              final data = await api.classVisits(cookie, student, log);
              if (owner != cache.scope) throw StateError('Account changed');
              await cache.saveVisits(owner, id, data);
              if (owner != cache.scope) throw StateError('Account changed');
              return (data: data, stamp: null);
            } catch (e) {
              if (e is PulseApiException &&
                  (e.denied || e.sessionExpired || e.unsupportedService)) {
                if (owner == cache.scope) await AcademicCache.clear();
                rethrow;
              }
            }
          }
          final saved = await cache.visits(owner, id);
          if (saved == null) throw StateError('History unavailable');
          return (data: saved.history, stamp: saved.saved);
        },
        coursework: (lesson) => CourseworkPage(
          api: api,
          cookie: cookie,
          student: student,
          log: log,
          subject: subject,
          lesson: lesson,
        ),
      ),
    ),
  );
}

class CourseAttendanceLink extends StatelessWidget {
  const CourseAttendanceLink({
    super.key,
    required this.api,
    required this.cookie,
    required this.student,
    required this.subject,
    required this.log,
    required this.full,
    this.enabled = true,
    this.offline = false,
    required this.ratings,
    required this.official,
  });
  final PulseApi api;
  final String cookie, student, subject;
  final CourseLog log;
  final bool full, enabled, offline;
  final List<Rating> ratings;
  final bool official;
  @override
  Widget build(BuildContext context) {
    final count = log.counts;
    final caption = [
      if (offline && enabled) tr(context, 'Сохранено', 'Saved on device'),
      if (log.label.isNotEmpty) log.label,
      if (count != null && count.total > 0)
        '${_status(context, VisitStatus.present)} · ${count.present} / ${count.total}',
    ].join('\n');
    final item = CampusListItem(
      headline: full
          ? subject
          : tr(context, 'История посещений', 'Attendance history'),
      supportingText: caption.isEmpty ? null : caption,
      navigation: enabled,
      showDivider: false,
      onTap: !enabled
          ? null
          : () => openCourse(
              context,
              api: api,
              cookie: cookie,
              student: student,
              subject: subject,
              ratings: ratings,
              official: official,
              log: log,
              offline: offline,
            ),
    );
    if (!full || count == null || count.total <= 0) return item;
    return Column(
      children: [
        item,
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: _VisitBar(counts: count),
        ),
      ],
    );
  }
}

class _VisitBar extends StatelessWidget {
  const _VisitBar({required this.counts});
  final VisitCounts counts;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final remaining = counts.total - counts.present - counts.excused;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        height: 12,
        child: Row(
          children: [
            for (final (n, color) in [
              (counts.present, scheme.primary),
              (counts.excused, scheme.tertiary),
              (remaining, scheme.surfaceContainerHighest),
            ])
              if (n > 0)
                Expanded(
                  flex: n,
                  child: ColoredBox(
                    color: color,
                    child: const SizedBox.expand(),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _VisitPage extends StatefulWidget {
  const _VisitPage({
    required this.subject,
    required this.log,
    required this.load,
    required this.offline,
    required this.coursework,
    required this.ratings,
    required this.official,
  });
  final String subject;
  final List<Rating> ratings;
  final bool official;
  final CourseLog log;
  final bool offline;
  final Future<({VisitHistory data, DateTime? stamp})> Function(bool) load;
  final Widget Function(String?) coursework;
  @override
  State<_VisitPage> createState() => _VisitState();
}

class _VisitState extends State<_VisitPage> {
  late var result = widget.load(widget.offline);

  VisitStatus? filter;
  DateTime? month;
  bool compact = false;
  void refresh() => setState(() {
    filter = null;
    month = null;
    result = widget.load(false);
  });
  @override
  Widget build(BuildContext context) => CampusScaffold(
    scrollBehind: true,
    appBar: CampusAppBar(
      title: Text(tr(context, 'История посещений', 'Attendance history')),
      actions: [
        IconButton(
          onPressed: refresh,
          tooltip: tr(context, 'Обновить', 'Refresh'),
          icon: const GlyphIcon(AppGlyphs.refresh),
        ),
      ],
    ),
    body: CampusPageBody(
      child: FutureBuilder(
        future: result,
        builder: (context, snapshot) {
          final history = snapshot.data?.data;
          final stamp = snapshot.data?.stamp;

          final months = <DateTime>{
            for (final l in history?.lessons ?? const <ClassVisit>[])
              if (l.start case final d?) DateTime.utc(d.year, d.month),
          }.toList()..sort((a, b) => b.compareTo(a));
          final options = [
            null,
            ...VisitStatus.values.where(
              (s) => history?.lessons.any((l) => l.status == s) ?? false,
            ),
          ];
          final lessons =
              history?.lessons
                  .where(
                    (l) =>
                        (filter == null || l.status == filter) &&
                        (month == null ||
                            (l.start?.month == month!.month &&
                                l.start?.year == month!.year)),
                  )
                  .toList() ??
              <ClassVisit>[];
          return TopBarScroll(
            builder: (inset) => ListView(
              padding: inset + AaPageLayout.insets(context),
              children: [
                Text(
                  widget.subject,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                if (widget.log.label.isNotEmpty) Text(widget.log.label),
                if (stamp != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Row(
                      children: [
                        const Icon(Icons.offline_pin_outlined),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${tr(context, "Сохранено", "Saved on device")} · ${MaterialLocalizations.of(context).formatCompactDate(stamp)} · ${TimeOfDay.fromDateTime(stamp).format(context)}',
                          ),
                        ),
                      ],
                    ),
                  ),
                if (stamp == null &&
                    history != null &&
                    (history.lessons.isNotEmpty || widget.log.year.isNotEmpty))
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: CampusButton.action(
                      style: CampusButtonStyle.tonal,
                      onPressed: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => widget.coursework(
                            history.lessons
                                    .where((l) => l.module.isNotEmpty)
                                    .firstOrNull
                                    ?.id ??
                                history.lessons.firstOrNull?.id,
                          ),
                        ),
                      ),
                      label: Text(tr(context, 'Задания СДО', 'Coursework')),
                    ),
                  ),
                const SizedBox(height: 18),
                for (final rating in widget.ratings)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: DashboardCard(
                      child: GradeProgress(
                        rating: rating,
                        expanded: true,
                        official: widget.official,
                      ),
                    ),
                  ),
                if (snapshot.connectionState == ConnectionState.waiting)
                  const CampusProgress.compact()
                else if (history == null)
                  DashboardCard(
                    child: Column(
                      children: [
                        Text(
                          tr(
                            context,
                            'Не удалось загрузить данные.',
                            'Could not load records.',
                          ),
                        ),
                        CampusButton.text(
                          onPressed: refresh,
                          child: Text(tr(context, 'Повторить', 'Retry')),
                        ),
                      ],
                    ),
                  )
                else ...[
                  if (history.types.isNotEmpty || widget.log.counts != null)
                    DashboardCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (widget.log.counts case final counts?)
                            _summary(tr(context, 'Всего', 'Total'), counts),
                          for (final row in history.types)
                            _summary(row.label, row.counts),
                        ],
                      ),
                    ),
                  const SizedBox(height: 14),
                  if (history.lessons.isNotEmpty) ...[
                    AaSegments<bool>(
                      options: const [false, true],
                      value: compact,
                      labelFor: (value) => value
                          ? tr(context, 'Кратко', 'Compact')
                          : tr(context, 'Подробно', 'Detailed'),
                      onChanged: (v) => setState(() => compact = v),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (options.length > 2)
                        AaPicker(
                          label: tr(context, 'Отметка', 'Visit status'),
                          options: [
                            for (final s in options)
                              s == null
                                  ? tr(context, 'Все занятия', 'All classes')
                                  : _status(context, s),
                          ],
                          selected: options.indexOf(filter),
                          onChanged: (i) => setState(() => filter = options[i]),
                        ),
                      if (months.length > 1)
                        AaPicker(
                          label: tr(context, 'Все месяцы', 'All months'),
                          options: [
                            tr(context, 'Все месяцы', 'All months'),
                            for (final date in months)
                              MaterialLocalizations.of(context)
                                  .formatMonthYear(date),
                          ],
                          selected: month == null
                              ? 0
                              : months.indexOf(month!) + 1,
                          onChanged: (i) => setState(
                            () => month = i == 0 ? null : months[i - 1],
                          ),
                        ),
                    ],
                  ),
                  if (filter != null || month != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        '${lessons.length} / ${history.lessons.length}',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ),
                  if (lessons.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: Text(tr(context, 'Нет записей', 'No records')),
                      ),
                    ),
                  for (final lesson in lessons) _lesson(lesson, stamp != null),
                ],
              ],
            ),
          );
        },
      ),
    ),
  );
  Widget _summary(String label, VisitCounts counts) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.titleMedium),
          if (counts.total > 0) ...[
            const SizedBox(height: 8),
            _VisitBar(counts: counts),
          ],
          const SizedBox(height: 8),
          Text(
            [
              '${_status(context, VisitStatus.present)} · ${counts.present} / ${counts.total}',
              if (counts.excused > 0)
                '${_status(context, VisitStatus.excused)} · ${counts.excused}',
            ].join('   '),
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: colors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _lesson(ClassVisit lesson, bool saved) {
    final local = MaterialLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final color = switch (lesson.status) {
      VisitStatus.present => scheme.primary,
      VisitStatus.absent => scheme.error,
      _ => scheme.onSurfaceVariant,
    };
    String time(DateTime date) => local.formatTimeOfDay(
      TimeOfDay.fromDateTime(date),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final start = lesson.start;
    final when = [
      if (start != null) local.formatMediumDate(start),
      if (start != null)
        '${[time(start), if (lesson.end != null) time(lesson.end!)].join("–")} MSK',
      if (lesson.online) tr(context, 'Онлайн', 'Online'),
    ].join(' · ');
    if (compact) {
      return CampusListItem(
        headline: when.isEmpty ? lesson.type : when,
        supportingText: _status(context, lesson.status),
        leading: Icon(Icons.circle, size: 12, color: color),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: DashboardCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (when.isNotEmpty)
              Text(when, style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 4),
            Text(
              lesson.type.isEmpty
                  ? tr(context, 'Занятие', 'Class')
                  : lesson.type,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (lesson.discipline.isNotEmpty)
              Text(
                lesson.discipline,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            for (final (icon, label) in [
              if (lesson.markedLesson case final date?
                  when date != lesson.start)
                (
                  Icons.event_available_outlined,
                  '${tr(context, "Отметка за", "Marked for")} · ${local.formatMediumDate(date)} · ${time(date)}',
                ),
              (Icons.person_outline, lesson.teacher),
              (Icons.place_outlined, lesson.location),
              (
                Icons.groups_outlined,
                lesson.subgroups.isEmpty
                    ? ''
                    : '${tr(context, "Подгруппа", "Subgroup")} · ${lesson.subgroups.join(", ")}',
              ),
              (
                Icons.fact_check_outlined,
                lesson.author.isEmpty
                    ? ''
                    : '${tr(context, "Отметил", "Recorded by")} · ${lesson.author}',
              ),
            ])
              if (label.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    children: [
                      Icon(icon, size: 17, color: scheme.onSurfaceVariant),
                      const SizedBox(width: 8),
                      Expanded(child: Text(label)),
                    ],
                  ),
                ),
            if (lesson.module.isNotEmpty && saved)
              Text(lesson.module)
            else if (lesson.module.isNotEmpty)
              CampusButton.text(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => widget.coursework(lesson.id),
                  ),
                ),
                child: Text(lesson.module),
              ),
            if (lesson.score != null)
              Text('Moodle · ${lesson.score!.toStringAsFixed(1)}'),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  switch (lesson.status) {
                    VisitStatus.present => Icons.check_circle_outline_rounded,
                    VisitStatus.absent => Icons.cancel_outlined,
                    VisitStatus.excused => Icons.event_available_outlined,
                    VisitStatus.unknown => Icons.help_outline_rounded,
                  },
                  size: 19,
                  color: color,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _status(context, lesson.status),
                    style: TextStyle(color: color, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class SemesterAttendance extends StatelessWidget {
  const SemesterAttendance({
    super.key,
    required this.subjects,
    required this.failed,
    required this.retry,
  });
  final List<SubjectRecord> subjects;
  final bool failed;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) {
    final logs = {
      for (final subject in subjects)
        for (final log in subject.logs)
          (log.discipline, log.year, log.part, log.journal): log,
    };
    final counts = logs.values
        .map((l) => l.counts)
        .whereType<VisitCounts>()
        .where((c) => c.total > 0);
    final present = counts.fold(0, (n, c) => n + c.present);
    final total = counts.fold(0, (n, c) => n + c.total);
    final excused = counts.fold(0, (n, c) => n + c.excused);
    if (total == 0 && !failed) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DashboardCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (total > 0) ...[
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                children: [
                  Text(
                    '${(100 * present / total).round()}%',
                    style: style.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '${_status(context, VisitStatus.present)} · $present / $total',
                    style: style.titleSmall,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: (present / total).clamp(0, 1),
                minHeight: 8,
                borderRadius: BorderRadius.circular(12),
              ),
              if (excused > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    '${_status(context, VisitStatus.excused)} · $excused',
                  ),
                ),
              if (counts.length != logs.length)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    trf(
                      context,
                      'Учтены журналы: {count} из {total}.',
                      'Based on {count} of {total} class registers.',
                      {'count': counts.length, 'total': logs.length},
                    ),
                    style: style.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
            if (failed) ...[
              Text(
                tr(
                  context,
                  'Не удалось загрузить итоги посещаемости.',
                  'Attendance totals unavailable.',
                ),
              ),
              CampusButton.text(
                onPressed: retry,
                child: Text(tr(context, 'Повторить', 'Retry')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
