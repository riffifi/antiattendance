part of 'pulse_api.dart';

typedef MoodleCourse = ({String id, String title, String url});
typedef CourseworkTask = ({
  String title,
  String file,
  String grader,
  String feedback,
  DateTime? due,
  DateTime? submitted,
  DateTime? graded,
  double? score,
  double? maximum,
});

enum CourseworkState { available, missing, configuration, notEnrolled }

typedef CourseworkData = ({CourseworkState state, List<CourseworkTask> tasks});
typedef UpcomingLesson = ({
  DateTime start,
  DateTime? end,
  String type,
  String teachers,
  String rooms,
  String id,
});

DateTime? _moscowTime(Uint8List timestamp) {
  final seconds = timestamp.number(1);
  if (seconds <= 0) return null;
  return DateTime.fromMillisecondsSinceEpoch(
    seconds * 1000,
    isUtc: true,
  ).add(const Duration(hours: 3));
}

extension Coursework on PulseApi {
  Future<List<MoodleCourse>> linkedCourses(
    String cookie,
    String lessonId,
  ) async {
    if (lessonId.isEmpty) throw const FormatException();
    final data = await _inboxCall(
      cookie,
      '/rtu_tc.attendance.api.LessonService/GetAvailableMoodleCoursesForLesson',
      _field(1, utf8.encode(lessonId)),
    );
    if (data.text(1).isNotEmpty && data.text(1) != lessonId) {
      throw const FormatException();
    }
    return {
      for (final row in data.all(2))
        if (row.text(1).isNotEmpty)
          row.text(1): (id: row.text(1), title: row.text(2), url: row.text(3)),
    }.values.toList();
  }

  Future<UpcomingLesson?> nextLesson(
    String cookie,
    String student,
    CourseLog log,
  ) async {
    if (log.year.isEmpty || log.part.isEmpty) return null;
    final data = await _inboxCall(
      cookie,
      '/rtu_tc.attendance.api.LessonService/GetSoonestLessonOfDisciplineInYearPart',
      [
        ..._field(1, utf8.encode(log.discipline)),
        ..._field(2, utf8.encode(log.year)),
        ..._field(3, utf8.encode(log.part)),
        ..._field(4, utf8.encode(student)),
      ],
    );
    final lesson = data.one(1);
    final start = _moscowTime(lesson.one(2));
    if (start == null || lesson.text(1).isEmpty) return null;
    String join(List<String> values) =>
        values.where((s) => s.isNotEmpty).join(' ');
    return (
      id: lesson.text(1),
      start: start,
      end: _moscowTime(lesson.one(3)),
      type: lesson.one(5).text(2),
      teachers: lesson
          .all(6)
          .map((t) => join([t.text(3), t.text(2), t.one(4).text(1)]))
          .join(', '),
      rooms: lesson.all(8).map((r) => join([r.text(2), r.text(3)])).join(', '),
    );
  }

  Future<CourseworkData> coursework(
    String cookie,
    String student,
    String course,
  ) async {
    if (student.isEmpty || course.isEmpty) throw const FormatException();
    final data = await _inboxCall(
      cookie,
      '/rtu_tc.attendance.api.LearnRatingScoreService/GetCurrentControlAssignmentsWithLRSScores',
      [..._field(1, utf8.encode(course)), ..._field(2, utf8.encode(student))],
    );
    final field = [1, 2, 3, 4].where((n) => data.all(n).isNotEmpty).single;
    final tasks = <CourseworkTask>[];
    for (final row in data.one(1).all(1)) {
      final info = row.one(1), mark = row.one(2);
      if (info.text(2).isEmpty) continue;
      tasks.add((
        title: info.text(2),
        due: _moscowTime(info.one(3)),
        submitted: _moscowTime(info.one(4)),
        grader: info.one(5).text(1),
        file: info.one(6).text(1),
        score: mark.all(1).isEmpty ? null : mark.one(1).decimal(1),
        maximum: mark.all(2).isEmpty ? null : mark.one(2).decimal(1),
        feedback: mark.one(3).text(1),
        graded: _moscowTime(mark.one(4)),
      ));
    }
    tasks.sort((a, b) {
      int rank(CourseworkTask t) => t.score != null
          ? 2
          : t.submitted != null
          ? 1
          : 0;
      final byStatus = rank(a).compareTo(rank(b));
      if (byStatus != 0) return byStatus;
      return (a.due?.millisecondsSinceEpoch ?? 8640000000000000).compareTo(
        b.due?.millisecondsSinceEpoch ?? 8640000000000000,
      );
    });
    return (state: CourseworkState.values[field - 1], tasks: tasks);
  }
}
