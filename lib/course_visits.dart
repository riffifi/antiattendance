part of 'pulse_api.dart';

typedef VisitCounts = ({int present, int excused, int total});
typedef CourseLog = ({
  String discipline,
  String year,
  String part,
  String journal,
  String label,
  VisitCounts? counts,
});

enum VisitStatus { present, absent, excused, unknown }

typedef ClassVisit = ({
  String id,
  String type,
  DateTime? start,
  DateTime? end,
  VisitStatus status,
  bool online,
  String module,
  MoodleCourse? course,
  String author,
  DateTime? markedLesson,
  String teacher,
  String location,
  String discipline,
  List<int> subgroups,
  double? score,
});
typedef VisitHistory = ({
  List<ClassVisit> lessons,
  List<({String label, VisitCounts counts})> types,
});

VisitCounts _counts(Uint8List data) =>
    (present: data.number(2), excused: data.number(3), total: data.number(4));
List<CourseLog> _courseLogs(
  Uint8List subject,
  Map<(String, String, String), VisitCounts> reports, {
  bool tutoring = false,
}) {
  final id = subject.one(1).text(1);
  if (id.isEmpty) return [];
  final unique = <(String, String, String), CourseLog>{};
  for (final element in subject.all(2)) {
    final year = tutoring ? '' : element.one(4).text(1);
    final part = tutoring ? '' : element.one(5).text(1);
    final journal = tutoring ? element.text(1) : '';
    if (journal.isEmpty && (year.isEmpty || part.isEmpty)) continue;
    unique[(year, part, journal)] = (
      discipline: id,
      year: year,
      part: part,
      journal: journal,
      label: tutoring
          ? element.text(2)
          : [
              element.one(4).text(2),
              element.one(5).text(2),
            ].where((s) => s.isNotEmpty).join(' · '),
      counts: reports[(id, year, part)],
    );
  }
  return unique.values.toList();
}

extension CourseVisits on PulseApi {
  Future<VisitHistory> classVisits(
    String cookie,
    String student,
    CourseLog log,
  ) async {
    if (serverAccountId(cookie) != null ||
        student.isEmpty ||
        log.discipline.isEmpty ||
        (log.journal.isEmpty && (log.year.isEmpty || log.part.isEmpty))) {
      throw const FormatException();
    }
    final data = await _call(
      cookie,
      '/rtu_tc.attendance.api.AttendanceService/GetStudentAttendancesOfDisciplineInVisitingLog',
      [
        ..._field(1, utf8.encode(student)),
        ..._field(2, utf8.encode(log.discipline)),
        if (log.journal.isNotEmpty)
          ..._field(3, utf8.encode(log.journal))
        else
          ..._field(4, [
            ..._field(1, utf8.encode(log.year)),
            ..._field(2, utf8.encode(log.part)),
          ]),
      ],
    );
    VisitStatus status(Uint8List record) {
      final mark = record.one(7);
      if (mark.all(1).isNotEmpty) return VisitStatus.absent;
      if (mark.all(2).isNotEmpty) return VisitStatus.present;
      if (mark.all(3).isNotEmpty) return VisitStatus.excused;
      return VisitStatus.unknown;
    }

    final marks = {
      for (final mark in data.all(2))
        if (mark.text(6).isNotEmpty) mark.text(6): mark,
    };
    String name(Uint8List person) => [
      person.text(3),
      person.text(2),
      person.one(4).text(1),
    ].where((s) => s.isNotEmpty).join(' ');
    final lessons = <String, ClassVisit>{};
    for (final group in data.all(4)) {
      for (final row in group.all(2)) {
        final lesson = row.one(2);
        final id = lesson.text(1);
        if (id.isEmpty) continue;
        final local = status(row.one(1));
        final score = row.one(3).one(1);
        final mark = marks[row.one(4).text(1)] ?? Uint8List(0);
        final meta = mark.one(7).one(2);
        final date = mark.one(7).one(3);
        final minutes = mark.one(7).one(4).number(3);
        final groups = <int>[];
        for (final packed in lesson.all(9)) {
          int offset = 0;
          while (offset < packed.length) {
            final (value, next) = _readVarint(packed, offset);
            groups.add(value);
            offset = next;
          }
        }
        lessons[id] = (
          author: name(mark.one(5)),
          markedLesson:
              date.number(1) > 0 &&
                  date.number(2) > 0 &&
                  date.number(3) > 0 &&
                  minutes > 0
              ? DateTime.utc(
                  date.number(1),
                  date.number(2),
                  date.number(3),
                  minutes ~/ 60,
                  minutes % 60,
                )
              : null,
          teacher: name(meta.one(3)),
          location: meta.one(4).text(2),
          discipline: meta.one(2).text(2),
          subgroups: groups,
          id: id,
          type: lesson.one(10).text(2),
          start: _moscowTime(lesson.one(2)),
          end: _moscowTime(lesson.one(3)),
          status: local == VisitStatus.unknown ? status(group.one(1)) : local,
          online: lesson.number(7) != 0,
          module: lesson.one(8).text(2),
          course: lesson.one(8).one(6).text(1).isEmpty
              ? null
              : (
                  id: lesson.one(8).one(6).text(1),
                  title: lesson.one(8).one(6).text(2),
                  url: lesson.one(8).one(6).text(3),
                ),
          score: row.one(3).all(1).isEmpty ? null : score.decimal(1),
        );
      }
    }
    return (
      lessons: lessons.values.toList()
        ..sort(
          (a, b) => (b.start?.millisecondsSinceEpoch ?? 0).compareTo(
            a.start?.millisecondsSinceEpoch ?? 0,
          ),
        ),
      types: [
        for (final type in data.all(3))
          if (type.all(4).isNotEmpty)
            (label: type.one(1).text(2), counts: _counts(type.one(4))),
      ],
    );
  }
}
