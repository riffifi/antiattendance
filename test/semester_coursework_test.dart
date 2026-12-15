import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/pulse_api.dart';
import 'package:antiattendance/semester_coursework.dart';
import 'package:antiattendance/server_sessions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'pulse_api_test.dart' show frame;
import 'pulse_inbox_test.dart' show f, t;
import 'server_workspace_test.dart' show settleNetwork;
import 'coursework_test.dart' show log;

class _Service extends SessionServerClient {
  _Service() : super('https://aa.example');
  int requests = 0, visits = 0, active = 0, peak = 0;
  bool overdue = false;
  bool failOne = false, noWork = false;
  @override
  Future<http.StreamedResponse> studentService(
    String operation,
    List<int> data,
  ) async {
    active++;
    if (active > peak) peak = active;
    await Future<void>.value();
    active--;
    if (operation == 'GetStudentAttendancesOfDisciplineInVisitingLog') {
      visits++;
      if (failOne && visits == 2) throw const FormatException();
    }
    if (operation == 'GetCurrentControlAssignmentsWithLRSScores') requests++;
    final body = switch (operation) {
      'GetMeInfo' => f(1, f(1, t(1, 'owner'))),
      'GetStudentsOfHuman' => f(1, f(1, t(2, 's'))),
      'GetStudentTermPlansWithDisciplines' => [
        ...f(1, [
          8,
          3,
          ...f(2, [
            ...f(1, [...t(1, 'd'), ...t(2, 'Math')]),
            ...f(2, [...t(1, 'a'), ...f(4, t(1, 'y')), ...f(5, t(1, 'p'))]),
          ]),
        ]),
        16,
        3,
      ],
      'GetStudentAttendancesOfDisciplineInVisitingLog' => f(
        4,
        f(
          2,
          f(2, [
            ...t(1, 'lesson'),
            ...f(
              8,
              f(6, [
                ...t(1, 'course'),
                ...t(2, 'Algebra'),
                ...t(3, 'https://online-edu.mirea.ru/course/view.php?id=312'),
              ]),
            ),
          ]),
        ),
      ),
      'GetCurrentControlAssignmentsWithLRSScores' =>
        noWork
            ? f(2, [])
            : f(1, [
                ...f(1, f(1, t(2, 'Project'))),
                if (overdue)
                  ...f(
                    1,
                    f(1, [
                      ...t(2, 'Late'),
                      ...f(3, [8, 60]),
                    ]),
                  ),
                ...f(1, [...f(1, t(2, 'Test')), ...f(2, f(1, []))]),
                ...f(
                  1,
                  f(1, [
                    ...t(2, 'Essay'),
                    ...f(4, [8, 60]),
                  ]),
                ),
              ]),
      _ => throw StateError(operation),
    };
    return http.StreamedResponse(Stream.value(frame(body)), 200);
  }
}

void main() {
  late _Service server;
  late PulseApi api;
  setUp(() {
    server = _Service();
    api = PulseApi(server: server);
  });
  tearDown(() {
    api.close();
    server.close();
  });
  final StudyTerm term = (
    number: 3,
    subjects: [
      for (int i = 0; i < 7; i++)
        (
          title: 'Subject $i',
          logs: <CourseLog>[log],
          grades: <String>[],
          ratings: <Rating>[],
        ),
    ],
  );
  test('one request per shared Moodle course with partial failures', () async {
    server.failOne = true;
    final snapshots = <SemesterWork>[];
    final work = await api.semesterWork(
      PulseApi.linkedSession,
      's',
      term,
      active: () => true,
      progress: (done, total, data) {
        snapshots.add(data);
      },
    );
    expect(server.peak, lessThanOrEqualTo(3));
    expect(server.requests, 1);
    expect(server.visits, 7);
    expect(work.tasks, hasLength(3));
    expect(work.reports.values.single, 'Algebra');
    expect(work.failed, hasLength(1));
    expect(snapshots, hasLength(7));
    expect(
      work.tasks.where((row) => pendingTask(row.task)).single.task.title,
      'Project',
    );
  });
  test(
    'Moodle gradebook remains available without Pulse assignments',
    () async {
      server.noWork = true;
      final work = await api.semesterWork(
        PulseApi.linkedSession,
        's',
        term,
        active: () => true,
        progress: (_, _, _) {},
      );
      expect(work.tasks, isEmpty);
      expect(
        work.reports.keys.single.toString(),
        'https://online-edu.mirea.ru/grade/report/user/index.php?id=312',
      );
      expect(server.requests, 1);
    },
  );
  test('leaving the page stops scheduling more requests', () async {
    var active = true;
    await api.semesterWork(
      PulseApi.linkedSession,
      's',
      term,
      active: () => active,
      progress: (_, _, _) {
        active = false;
      },
    );
    expect(server.visits, lessThanOrEqualTo(3));
  });
  testWidgets('semester work distinguishes ungraded tasks and recorded zero', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: SemesterCourseworkPage(
          server: server,
          session: null,
          onSession: (_) => fail('unexpected login'),
        ),
      ),
    );
    await settleNetwork(tester);
    expect(find.text('2 / 3'), findsOneWidget);
    expect(find.text('Project'), findsOneWidget);
    expect(find.text('Algebra'), findsOneWidget);
    expect(find.text('Test'), findsNothing);
    await tester.tap(find.textContaining('Completed').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Test'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Test'), findsOneWidget);
    expect(find.text('Essay'), findsOneWidget);
    expect(find.text('Project'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('deadline picker isolates overdue work', (tester) async {
    server.overdue = true;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: SemesterCourseworkPage(
          server: server,
          session: null,
          onSession: (_) => fail('unexpected login'),
        ),
      ),
    );
    await settleNetwork(tester);
    expect(find.text('2 / 4'), findsOneWidget);
    await tester.tap(find.text('All deadlines'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Past due · 1'));
    await tester.pumpAndSettle();
    expect(find.text('Late'), findsOneWidget);
    expect(find.text('Project'), findsNothing);
  });
}
