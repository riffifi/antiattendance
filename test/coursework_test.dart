import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/coursework_page.dart';
import 'package:antiattendance/pulse_api.dart';
import 'package:antiattendance/server_sessions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'pulse_api_test.dart' show frame;
import 'pulse_inbox_test.dart' show f, t;
import 'server_workspace_test.dart' show settleNetwork;
import 'grade_progress_test.dart' show decimal;

const log = (
  discipline: 'd',
  year: 'y',
  part: 'p',
  journal: '',
  label: 'Term 3',
  counts: null,
);

class _Gateway extends SessionServerClient {
  _Gateway() : super('https://aa.example');
  int state = 1;
  final calls = <String, List<int>>{};
  @override
  Future<http.StreamedResponse> studentService(
    String operation,
    List<int> data,
  ) async {
    calls[operation] = data.sublist(5);
    final reply = switch (operation) {
      'GetAvailableMoodleCoursesForLesson' => [
        ...t(1, 'lesson'),
        ...f(2, [...t(1, 'c'), ...t(2, 'Math 3')]),
      ],
      'GetSoonestLessonOfDisciplineInYearPart' => f(1, [
        ...t(1, 'lesson'),
        ...f(2, [8, 60]),
        ...f(6, t(3, 'Teacher')),
        ...f(8, t(2, 'B-2')),
      ]),
      'GetCurrentControlAssignmentsWithLRSScores' =>
        state == 1
            ? f(1, [
                ...f(1, [
                  ...f(1, [
                    ...t(2, 'Essay'),
                    ...f(4, [8, 90]),
                    ...f(6, t(1, 'essay.pdf')),
                  ]),
                  ...f(2, [
                    ...f(1, []),
                    ...f(2, decimal(1, 10)),
                    ...f(3, t(1, '<p>Redo</p>')),
                  ]),
                ]),
                ...f(
                  1,
                  f(1, [
                    ...t(2, 'Quiz'),
                    ...f(3, [8, 110]),
                  ]),
                ),
              ])
            : f(state, []),
      _ => throw StateError(operation),
    };
    return http.StreamedResponse(Stream.value(frame(reply)), 200);
  }
}

void main() {
  late _Gateway server;
  late PulseApi api;
  const cookie = PulseApi.linkedSession;
  setUp(() {
    server = _Gateway();
    api = PulseApi(server: server);
  });
  tearDown(() {
    api.close();
    server.close();
  });
  test(
    'linked course sends student and course in the correct fields',
    () async {
      final lesson = await api.nextLesson(cookie, 's', log);
      expect(lesson!.start, DateTime.utc(1970, 1, 1, 3, 1));
      expect(lesson.teachers, 'Teacher');
      expect(lesson.rooms, 'B-2');
      final courses = await api.linkedCourses(cookie, lesson.id);
      final result = await api.coursework(cookie, 's', courses.single.id);
      expect(server.calls['GetCurrentControlAssignmentsWithLRSScores'], [
        ...t(1, 'c'),
        ...t(2, 's'),
      ]);
      expect(result.tasks.first.title, 'Quiz');
      expect(result.tasks.first.score, isNull);
      expect(result.tasks.last.score, 0);
      expect(result.tasks.last.maximum, 10);
      expect(result.tasks.last.file, 'essay.pdf');
    },
  );
  test(
    'non-enrollment, absent score scheme and invalid setup stay distinct',
    () async {
      for (final value in [2, 3, 4]) {
        server.state = value;
        final result = await api.coursework(cookie, 's', 'c');
        expect(result.state, CourseworkState.values[value - 1]);
        expect(result.tasks, isEmpty);
      }
    },
  );
  testWidgets(
    'phone shows linked coursework without browser or second sign-in',
    (tester) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: CourseworkPage(
            api: api,
            cookie: cookie,
            student: 's',
            subject: 'Math',
            lesson: null,
            log: log,
          ),
        ),
      );
      await settleNetwork(tester);
      expect(find.text('Quiz'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -510));
      await tester.pumpAndSettle();
      expect(find.text('0 / 10'), findsOneWidget);
      expect(find.text('Redo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
