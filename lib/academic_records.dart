part of 'pulse_api.dart';

typedef StudentRecord = ({String id, String label});
typedef ScorePart = ({String title, double points, int limit});
typedef MarkBorder = ({String label, int minimum});
typedef Rating = ({
  double score,
  int maximum,
  double perVisit,
  double potential,
  List<ScorePart> parts,
  List<MarkBorder> borders,
  String control,
  String period,
  String year,
  String termPart,
});

Rating _rating(Uint8List info, Uint8List element) {
  final result = info.one(4);
  final registry = element.one(2);
  final controls = registry.all(3).toList();
  final controlIds = controls.map((c) => c.text(1)).toSet();
  final earned = {for (final row in result.all(1)) row.text(1): row.decimal(2)};
  final parts = <ScorePart>[];
  for (final category in info.all(2)) {
    for (final type in category.all(2)) {
      final id = type.text(1);
      if (id.isEmpty) continue;
      parts.add((
        title: type.text(2),
        points: earned.remove(id) ?? 0.0,
        limit: type.number(4),
      ));
    }
  }
  final borders = <MarkBorder>{};
  for (final border in info.all(3)) {
    final id = border.text(5);
    if (id.isNotEmpty && controlIds.isNotEmpty && !controlIds.contains(id)) {
      continue;
    }
    final numeric = border.one(4).number(1);
    final mark =
        numeric > 0 && (border.number(6) == 2 || border.text(3).isEmpty)
        ? '$numeric'
        : border.text(3);
    if (mark.isNotEmpty) borders.add((label: mark, minimum: border.number(2)));
  }
  final part = registry.number(6), total = registry.one(2).number(6);
  return (
    score: result.decimal(2),
    maximum: info.number(5),
    parts: parts,
    borders: borders.toList()..sort((a, b) => a.minimum.compareTo(b.minimum)),
    perVisit: info.decimal(7),
    potential: info.decimal(6),
    control: controls
        .map((c) => c.text(3).isEmpty ? c.text(2) : c.text(3))
        .where((v) => v.isNotEmpty)
        .join(' · '),
    period: part > 0 && total > 1 ? '$part / $total' : '',
    year: element.one(4).text(1),
    termPart: element.one(5).text(1),
  );
}

typedef SubjectRecord = ({
  String title,
  List<String> grades,
  List<Rating> ratings,
  List<CourseLog> logs,
});
typedef StudyTerm = ({int number, List<SubjectRecord> subjects});

extension _Message on Uint8List {
  Iterable<Uint8List> all(int field) =>
      _entries(this)
          .where((entry) => entry.key == field)
          .map((entry) => entry.value);
  Uint8List one(int field) => all(field).firstOrNull ?? Uint8List(0);
  String text(int field) => utf8.decode(one(field)).trim();
  double decimal(int field) {
    final bytes = one(field);
    return bytes.isEmpty
        ? 0
        : ByteData.sublistView(bytes).getFloat64(0, Endian.little);
  }

  int number(int field) {
    final value = one(field);
    return value.isEmpty ? 0 : _readVarint(value, 0).$1;
  }
}

typedef LanguageChoice = ({int language, bool editable});
const _languageService =
    '/rtu_tc.not_scheduled_lessons.api.StudentLanguageService';

extension AcademicRecords on PulseApi {
  Future<LanguageChoice?> studyLanguage(String cookie, String student) async {
    final data = await _call(
      cookie,
      '$_languageService/GetStudentLanguageState',
      _field(1, utf8.encode(student)),
    );
    if (data.all(1).isNotEmpty) return null;
    final state = data.all(2).firstOrNull;
    if (state == null || state.number(1) > 5) throw const FormatException();
    return (language: state.number(1), editable: state.number(2) == 1);
  }

  Future<bool> saveStudyLanguage(
    String cookie,
    String student,
    int language,
  ) async {
    RangeError.checkValueInInterval(language, 1, 5);
    final data = await _call(
      cookie,
      '$_languageService/UpsertStudentLanguage',
      [..._field(1, utf8.encode(student)), 16, language],
    );
    return switch (data.number(1)) {
      1 => true,
      3 => false,
      _ => throw const FormatException(),
    };
  }

  Future<String> _currentHuman(String cookie) async {
    if (serverAccountId(cookie) != null) throw const FormatException();
    final profile = await _call(
      cookie,
      '/rtu_tc.rtu_attend.app.UserService/GetMeInfo',
      [..._field(1, utf8.encode('https://$pulseHost')), 24, 1],
    );
    final human = profile.one(1).one(1).text(1);
    if (human.isEmpty) throw const FormatException();
    return human;
  }

  Future<List<StudentRecord>> students(String cookie) async {
    final human = await _currentHuman(cookie);
    final data = await _call(
      cookie,
      '/rtu_tc.student.api.StudentService/GetStudentsOfHuman',
      _field(1, utf8.encode(human)),
    );
    return [
      for (final row in data.all(1))
        if (row.one(1).text(2).isNotEmpty)
          (
            id: row.one(1).text(2),
            label: [
              row.one(2).text(2),
              row.one(1).text(3),
            ].where((v) => v.isNotEmpty).join(' · '),
          ),
    ];
  }

  Future<({int current, List<StudyTerm> terms, bool scoresFailed})> studyPlan(
    String cookie,
    StudentRecord student, {
    int? semester,
    bool includeScores = true,
  }) async {
    if (serverAccountId(cookie) != null) throw const FormatException();
    final data = await _call(
      cookie,
      '/rtu_tc.student.api.StudentService/GetStudentTermPlansWithDisciplines',
      _field(1, utf8.encode(student.id)),
    );
    final current = data.number(2);
    final ids = {
      for (final term in data.all(1))
        if (term.number(1) == (semester ?? current))
          for (final subject in term.all(2))
            if (subject.one(1).text(1).isNotEmpty) subject.one(1).text(1),
    };
    final attendance = <(String, String, String), VisitCounts>{};
    final ratings = <String, Uint8List>{};
    bool scoresFailed = false;
    if (includeScores && ids.isNotEmpty) {
      try {
        final reports = await _call(
          cookie,
          '/rtu_tc.attendance.api.LearnRatingScoreService/GetAttendancesAndLRSByDisciplinesIds',
          [
            for (final id in ids) ..._field(1, utf8.encode(id)),
            ..._field(2, utf8.encode(student.id)),
          ],
        );
        for (final report in reports.all(1)) {
          for (final part in report.all(3)) {
            final period = part.one(1);
            if (part.one(2).all(2).isNotEmpty) {
              attendance[(report.text(1), period.text(1), period.text(2))] =
                  _counts(part.one(2).one(2));
            }
            for (final info in part.all(4)) {
              if (info.text(1).isNotEmpty && info.all(4).isNotEmpty) {
                ratings[info.text(1)] = info;
              }
            }
          }
        }
      } catch (error) {
        if (error is PulseApiException &&
            (error.sessionExpired || error.denied)) {
          rethrow;
        }
        scoresFailed = true;
      }
    }
    return (
      scoresFailed: scoresFailed,
      current: current,
      terms: [
        for (final term in data.all(1))
          (
            number: term.number(1),
            subjects: [
              for (final subject in term.all(2))
                (
                  title: subject.one(1).text(2),
                  logs: _courseLogs(subject, attendance),
                  ratings: [
                    for (final element in subject.all(2))
                      if (ratings[element.text(1)] case final info?)
                        _rating(info, element),
                  ],
                  grades: [
                    for (final element in subject.all(2))
                      for (final mark in element.all(3))
                        if (mark.text(2).isNotEmpty) _assessment(mark),
                  ],
                ),
              for (final subject in term.all(3))
                (
                  title: subject.one(1).text(2),
                  logs: _courseLogs(subject, attendance, tutoring: true),
                  ratings: <Rating>[],
                  grades: <String>[],
                ),
              for (final planned in term.all(4))
                (
                  logs: <CourseLog>[],
                  title: planned.one(1).text(2).isEmpty
                      ? planned.one(1).one(3).text(2)
                      : planned.one(1).text(2),
                  ratings: <Rating>[],
                  grades: <String>[],
                ),
            ].where((subject) => subject.title.isNotEmpty).toList(),
          ),
      ],
    );
  }

  String _assessment(Uint8List mark) {
    final date = mark.one(5);
    return [
      if (mark.one(4).text(2).isNotEmpty) mark.one(4).text(2),
      mark.text(2),
      if (date.number(1) > 0)
        '${date.number(3)}.${date.number(2)}.${date.number(1)}',
    ].join(' · ');
  }
}

typedef Retake = ({
  String title,
  String place,
  DateTime? start,
  DateTime? end,
  List<String> groups,
});

extension RetakeSchedule on PulseApi {
  Future<List<Retake>> retakes(String cookie) async {
    if (serverAccountId(cookie) != null) throw const FormatException();
    final data = await _call(
      cookie,
      '/rtu_tc.student.api.StudentService/GetStudentDebtRetakes',
      const [],
    );
    DateTime? timestamp(Uint8List value) => value.isEmpty
        ? null
        : DateTime.fromMillisecondsSinceEpoch(
            value.number(1) * 1000,
            isUtc: true,
          ).add(const Duration(hours: 3));
    return [
      for (final debt in data.all(1))
        for (final slot in debt.all(3))
          (
            title: debt.text(2),
            place: slot.text(3),
            start: timestamp(slot.one(1)),
            end: timestamp(slot.one(2)),
            groups: [for (final group in slot.all(4)) group.text(1)],
          ),
    ];
  }
}

typedef Equipment = ({String id, String title, bool enabled});
typedef Booking = ({
  String id,
  String title,
  DateTime start,
  DateTime end,
  int status,
});

extension EquipmentBookings on PulseApi {
  Future<Uint8List> _bookingCall(String cookie, String method, List<int> body) {
    if (serverAccountId(cookie) != null) throw const FormatException();
    return _call(
      cookie,
      '/rtu_tc.reservations.api.ReservationService/$method',
      body,
    );
  }

  List<int> _timestamp(int field, DateTime instant) =>
      _field(field, [8, ..._varint(instant.millisecondsSinceEpoch ~/ 1000)]);

  Future<({List<Equipment> items, String next})> equipment(
    String cookie,
    String token,
  ) async {
    final data = await _bookingCall(cookie, 'GetEquipmentModels', [
      8,
      16,
      if (token.isNotEmpty) ..._field(2, _field(1, utf8.encode(token))),
    ]);
    return (
      items: [
        for (final item in data.all(1))
          (id: item.text(1), title: item.text(2), enabled: item.number(8) == 1),
      ],
      next: data.one(2).text(1),
    );
  }

  Future<({List<Booking> items, String next})> bookings(
    String cookie,
    String token,
  ) async {
    final data = await _bookingCall(cookie, 'GetMyReservations', [
      ..._timestamp(1, DateTime.utc(2000)),
      ..._timestamp(2, DateTime.utc(2060)),
      24,
      16,
      if (token.isNotEmpty) ..._field(4, _field(1, utf8.encode(token))),
    ]);
    DateTime moment(Uint8List stamp) => DateTime.fromMillisecondsSinceEpoch(
      stamp.number(1) * 1000,
      isUtc: true,
    );
    return (
      items: [
        for (final row in data.all(1))
          (
            id: row.text(1),
            title: row.all(2).map((item) => item.text(2)).join(', '),
            start: moment(row.one(3)),
            end: moment(row.one(4)),
            status: row.number(5),
          ),
      ],
      next: data.one(2).text(1),
    );
  }

  Future<bool> reserve(
    String cookie,
    Equipment item,
    DateTime start,
    DateTime end,
  ) async {
    if (!item.enabled ||
        item.id.isEmpty ||
        !end.isAfter(start) ||
        !start.isAfter(DateTime.now())) {
      throw const FormatException();
    }
    final result = await _bookingCall(cookie, 'ReserveEquipment', [
      ..._field(1, utf8.encode(item.id)),
      ..._timestamp(2, start),
      ..._timestamp(3, end),
    ]);
    return result.one(1).text(1).isNotEmpty;
  }

  Future<bool> cancelBooking(String cookie, Booking booking) async {
    if (booking.status != 1 || booking.id.isEmpty) {
      throw const FormatException();
    }
    final result = await _bookingCall(
      cookie,
      'CancelReservation',
      _field(1, utf8.encode(booking.id)),
    );
    return result.number(1) == 1;
  }
}
