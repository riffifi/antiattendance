import 'grade_progress.dart';
import 'course_visits_page.dart';

import 'package:material_ui/material_ui.dart';

import 'student_access.dart';
import 'campus_design.dart';
import 'frontend/dashboard_card.dart';
import 'frontend/flclashx/icons/app_glyphs.dart';
import 'frontend/flclashx/icons/glyph_icon.dart';
import 'frontend/material_controls.dart';
import 'frontend/page_layout.dart';
import 'l10n.dart';
import 'pulse_api.dart';
import 'server_sessions.dart';

class AcademicPage extends StatefulWidget {
  const AcademicPage({
    super.key,
    this.server,
    this.attendance = false,
    required this.session,
    required this.onSession,
  });
  final SessionServerClient? server;
  final bool attendance;
  final String? session;
  final ValueChanged<String?> onSession;
  @override
  State<AcademicPage> createState() => _AcademicPageState();
}

class _AcademicPageState extends State<AcademicPage> {
  late final _api = PulseApi(server: widget.server);
  late final _access = StudentAccess(
    linked: widget.server != null,
    session: widget.session,
    onSession: widget.onSession,
  );
  String? get _cookie => _access.cookie;
  @override
  void initState() {
    super.initState();
    if (_cookie != null) _load();
  }

  List<StudentRecord> _students = [];
  List<StudyTerm> _terms = [];
  bool _scoresFailed = false;
  int _current = 0;
  int _student = 0, _term = 0;
  bool _busy = false, _failed = false, _gradesOnly = true;

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  Future<void> _load({int? student, int? semester}) async {
    if (_busy) return;
    if (student == null && _terms.isNotEmpty) semester ??= _terms[_term].number;
    setState(() {
      _busy = true;
      _failed = false;
      if (student != null ||
          _terms.isEmpty ||
          semester != _terms[_term].number) {
        _terms = [];
      }
      if (student != null) _student = student;
    });
    try {
      if (_cookie == null) return;
      final cookie = _cookie!;
      if (_students.isEmpty) {
        _students = await _api.students(cookie);
        if (!mounted || _students.isEmpty) return;
      }
      final plan = await _api.studyPlan(
        cookie,
        _students[_student],
        semester: semester,
      );
      if (!mounted) return;
      _terms = plan.terms;
      _current = plan.current;
      _scoresFailed = plan.scoresFailed;
      _term = _terms.indexWhere(
        (term) => term.number == (semester ?? plan.current),
      );
      if (_term < 0) _term = 0;
    } catch (error) {
      _failed = true;
      if (error is PulseApiException && error.denied) _terms = [];
      if (mounted && _access.handle(error)) {
        _terms = [];
        _students = [];
        _student = 0;
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final subjects = _terms.isEmpty
        ? <SubjectRecord>[]
        : _terms[_term].subjects
              .where(
                (s) => widget.attendance
                    ? s.logs.isNotEmpty
                    : !_gradesOnly ||
                          s.grades.isNotEmpty ||
                          s.ratings.isNotEmpty ||
                          _terms[_term].number == _current,
              )
              .toList();
    return CampusScaffold(
      scrollBehind: true,
      appBar: CampusAppBar(
        title: Text(
          widget.attendance
              ? tr(context, 'Посещаемость по предметам', 'Course attendance')
              : tr(context, 'Оценки и учебный план', 'Grades and study plan'),
        ),
        actions: [
          if (_cookie != null)
            IconButton(
              tooltip: MaterialLocalizations.of(context)
                  .refreshIndicatorSemanticLabel,
              onPressed: _busy ? null : () => _load(),
              icon: const GlyphIcon(AppGlyphs.refresh),
            ),
        ],
      ),
      body: CampusPageBody(
        child: TopBarScroll(
          builder: (inset) => ListView(
            padding: inset + AaPageLayout.insets(context),
            children: [
              if (!widget.attendance && !_failed && _cookie != null && !_busy)
                CampusListItem(
                  headline: tr(context, 'Пересдачи', 'Retakes'),
                  navigation: true,
                  showDivider: false,
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => _RetakesPage(_api, _cookie!),
                    ),
                  ),
                ),
              if (_students.isNotEmpty)
                AaPicker(
                  label: tr(context, 'Группа', 'Group'),
                  options: [
                    for (final (i, s) in _students.indexed)
                      s.label.isEmpty ? '№ ${i + 1}' : s.label,
                  ],
                  selected: _student,
                  onChanged: _busy ? null : (i) => _load(student: i),
                ),
              if (_busy)
                const StudentServiceProgress()
              else if (_failed && _terms.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      const Icon(Icons.cloud_off_outlined),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          tr(
                            context,
                            'Не удалось обновить. Показаны предыдущие данные.',
                            'Refresh failed. Showing previous results.',
                          ),
                        ),
                      ),
                      CampusButton.text(
                        onPressed: () => _load(),
                        child: Text(tr(context, 'Повторить', 'Retry')),
                      ),
                    ],
                  ),
                )
              else if (_failed || _cookie == null)
                StudentAccessCard(
                  access: _access,
                  reload: () => _load(),
                  introduction: widget.attendance
                      ? tr(
                          context,
                          'Войдите в Пульс, чтобы увидеть историю посещений.',
                          'Sign in to Pulse to see attendance history.',
                        )
                      : tr(
                          context,
                          'Войдите в Пульс, чтобы увидеть оценки и предметы по семестрам.',
                          'Sign in to Pulse to see grades and courses by semester.',
                        ),
                ),
              if (_terms.isNotEmpty ||
                  (!_busy && !_failed && _cookie != null)) ...[
                if (_terms.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  AaPicker(
                    label: tr(context, 'Семестр', 'Semester'),
                    options: [
                      for (final term in _terms)
                        "${tr(context, 'Семестр', 'Semester')} ${term.number}",
                    ],
                    selected: _term,
                    onChanged: _busy
                        ? null
                        : (i) => _load(semester: _terms[i].number),
                  ),
                  const SizedBox(height: 12),
                  if (!widget.attendance)
                    AaSegments<bool>(
                      options: const [true, false],
                      value: _gradesOnly,
                      labelFor: (grades) => grades
                          ? tr(context, 'Оценки', 'Grades')
                          : tr(context, 'Предметы', 'Courses'),
                      onChanged: (v) => setState(() => _gradesOnly = v),
                    ),
                ],
                const SizedBox(height: 12),
                if (!widget.attendance &&
                    _scoresFailed &&
                    _terms.isNotEmpty &&
                    _terms[_term].number == _current)
                  Text(
                    tr(
                      context,
                      'Баллы БРС недоступны. Обновите страницу.',
                      'Course scores unavailable. Refresh to retry.',
                    ),
                  ),
                if (subjects.isEmpty)
                  CampusListItem(
                    headline: tr(context, 'Нет записей', 'No records'),
                    showDivider: false,
                  ),
                if (widget.attendance)
                  SemesterAttendance(
                    subjects: subjects,
                    failed: _scoresFailed,
                    retry: () => _load(),
                  ),
                if (widget.attendance)
                  for (final subject in subjects)
                    for (final log in subject.logs)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: DashboardCard(
                          padding: EdgeInsets.zero,
                          child: CourseAttendanceLink(
                            api: _api,
                            cookie: _cookie!,
                            student: _students[_student].id,
                            subject: subject.title,
                            log: log,
                            full: true,
                            ratings: subject.ratings,
                            official: subject.grades.isNotEmpty,
                          ),
                        ),
                      ),
                if (!widget.attendance)
                  for (final subject in subjects)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: DashboardCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: subject.logs.length != 1
                                  ? null
                                  : () => openCourse(
                                      context,
                                      api: _api,
                                      cookie: _cookie!,
                                      student: _students[_student].id,
                                      subject: subject.title,
                                      ratings: subject.ratings,
                                      official: subject.grades.isNotEmpty,
                                      log: subject.logs.single,
                                    ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    subject.title,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                  if (subject.ratings.isEmpty &&
                                      subject.grades.isEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 8),
                                      child: Text(
                                        tr(
                                          context,
                                          'Пока нет оценок',
                                          'No grades yet',
                                        ),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ),
                                  for (final rating in subject.ratings)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 10),
                                      child: GradeProgress(
                                        rating: rating,
                                        official: subject.grades.isNotEmpty,
                                        expanded: subject.logs.isEmpty,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            for (final grade in subject.grades)
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Text(
                                  grade,
                                  style: Theme.of(context).textTheme.bodyLarge,
                                ),
                              ),
                            for (final log in subject.logs)
                              CourseAttendanceLink(
                                api: _api,
                                cookie: _cookie!,
                                student: _students[_student].id,
                                subject: subject.title,
                                log: log,
                                full: false,
                                ratings: subject.ratings,
                                official: subject.grades.isNotEmpty,
                              ),
                          ],
                        ),
                      ),
                    ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RetakesPage extends StatefulWidget {
  const _RetakesPage(this.api, this.cookie);
  final PulseApi api;
  final String cookie;
  @override
  State<_RetakesPage> createState() => _RetakesPageState();
}

class _RetakesPageState extends State<_RetakesPage> {
  late Future<List<Retake>> _slots = widget.api.retakes(widget.cookie);
  @override
  Widget build(BuildContext context) {
    final strings = MaterialLocalizations.of(context);
    String time(DateTime date) => strings.formatTimeOfDay(
      TimeOfDay.fromDateTime(date),
      alwaysUse24HourFormat: true,
    );
    return CampusScaffold(
      scrollBehind: true,
      appBar: CampusAppBar(title: Text(tr(context, 'Пересдачи', 'Retakes'))),
      body: CampusPageBody(
        child: FutureBuilder<List<Retake>>(
          future: _slots,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CampusProgress.compact());
            }
            if (snapshot.hasError) {
              return Center(
                child: CampusButton.filled(
                  onPressed: () => setState(
                    () => _slots = widget.api.retakes(widget.cookie),
                  ),
                  child: Text(tr(context, 'Повторить', 'Retry')),
                ),
              );
            }
            final slots = snapshot.requireData;
            return TopBarScroll(
              builder: (inset) => ListView(
                padding: inset + AaPageLayout.insets(context),
                children: [
                  if (slots.isEmpty)
                    Text(tr(context, 'Нет записей', 'No records')),
                  for (final slot in slots)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: DashboardCard(
                        padding: EdgeInsets.zero,
                        child: CampusListItem(
                          headline: slot.title,
                          showDivider: false,
                          supportingText: [
                            if (slot.start case final start?)
                              '${strings.formatMediumDate(start)} · ${time(start)}${slot.end == null ? "" : "–${time(slot.end!)}"} MSK',
                            if (slot.place.isNotEmpty) slot.place,
                            if (slot.groups.isNotEmpty) slot.groups.join(', '),
                          ].join('\n'),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
