import 'package:antiattendance/aa_id.dart';
import 'package:antiattendance/academic_cache.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'server_contract_test.dart' show tokenGrant;

import 'package:antiattendance/academic_page.dart';
import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/pulse_api.dart';
import 'package:antiattendance/server_sessions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'pulse_api_test.dart' show frame;
import 'pulse_inbox_test.dart' show f, t;
import 'server_workspace_test.dart' show settleNetwork;

class _Service extends SessionServerClient {
  _Service() : super('https://aa.example');
  int? failure;
  bool multipleMonths = false;
  final calls = <String>[];
  List<int> request = [];
  @override
  Future<http.StreamedResponse> studentService(
    String operation,
    List<int> data,
  ) async {
    calls.add(operation);
    if (failure case final status?) {
      return http.StreamedResponse(Stream.value(<int>[]), status);
    }
    request = data.sublist(5);
    final period = [...t(1, 'y'), ...t(2, 'p')];
    final entry = [...t(1, 'a'), ...f(4, t(1, 'y')), ...f(5, t(1, 'p'))];
    List<int> lesson(String id, int mark, int seconds) => f(4, [
      if (mark != 0) ...f(1, f(7, f(mark, []))),
      ...f(2, [
        ...f(2, [
          if (id == 'b') ...f(9, [1, 2]),
          ...t(1, id),
          ...f(
            2,
            multipleMonths && id == 'b' ? [8, 128, 128, 128, 2] : [8, seconds],
          ),
          ...f(10, t(2, 'Lecture')),
        ]),
        if (id == 'b') ...f(4, t(1, 'm')),
      ]),
    ]);
    final message = switch (operation) {
      'GetMeInfo' => f(1, f(1, t(1, 'owner'))),
      'GetStudentsOfHuman' => f(1, f(1, t(2, 's'))),
      'GetStudentTermPlansWithDisciplines' => [
        ...f(1, [
          8,
          2,
          ...f(2, [
            ...f(1, [...t(1, 'd'), ...t(2, 'Physics')]),
            ...f(2, entry),
            ...f(2, entry),
          ]),
          ...f(3, [
            ...f(1, [...t(1, 't'), ...t(2, 'Lab')]),
            ...f(2, t(1, 'j')),
          ]),
        ]),
        16,
        2,
      ],
      'GetAttendancesAndLRSByDisciplinesIds' => f(1, [
        ...t(1, 'd'),
        ...f(3, [
          ...f(1, period),
          ...f(2, f(2, [16, 1, 24, 1, 32, 3])),
        ]),
        ...f(3, [
          ...f(1, [...t(1, 'y'), ...t(2, 'q')]),
          ...f(2, f(2, [16, 7, 32, 7])),
        ]),
      ]),
      'GetStudentAttendancesOfDisciplineInVisitingLog' => [
        ...f(2, [
          ...t(6, 'm'),
          ...f(5, t(3, 'Author')),
          ...f(7, [
            ...f(2, [...f(3, t(3, 'Teacher')), ...f(4, t(2, 'V-78'))]),
            ...f(3, [8, 234, 15, 16, 9, 24, 25]),
            ...f(4, [24, 220, 6]),
          ]),
        ]),
        ...lesson('a', 1, 10),
        ...lesson('b', 2, 90),
        ...lesson('c', 3, 50),
        ...lesson('d', 0, 1),
      ],
      _ => throw StateError(operation),
    };
    return http.StreamedResponse(Stream.value(frame(message)), 200);
  }
}

void main() {
  testWidgets(
    'restart offline restores visit counts and clears them after a denial',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      AaId.reset();
      addTearDown(AaId.reset);
      await AaId.acceptLogin(
        defaultAaIdUrl,
        AaIdSession.fromServer(tokenGrant()),
      );
      final server = _Service()..multipleMonths = true;
      addTearDown(server.close);
      Future<void> open() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: AcademicPage(
              attendance: true,
              server: server,
              session: null,
              onSession: (_) => fail('unexpected login'),
            ),
          ),
        );
        await settleNetwork(tester);
      }

      await open();
      expect(find.text('33%'), findsOneWidget);
      Future<void> checkJournal({required bool offline}) async {
        final link = find.text('Physics').first;
        await tester.ensureVisible(link);
        await tester.pumpAndSettle();
        final calls = server.calls.length;
        await tester.tap(link);
        await settleNetwork(tester);
        expect(server.calls.length, calls + (offline ? 0 : 1));
        expect(find.text('Teacher'), findsOneWidget);
        expect(find.text('Present'), findsOneWidget);
        if (offline) {
          expect(find.textContaining('Saved on device'), findsOneWidget);
          expect(find.text('Coursework'), findsNothing);
          await tester.ensureVisible(find.text('All months'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('All months'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('February 1970'));
          await tester.pumpAndSettle();
          expect(find.text('1 / 4'), findsOneWidget);
          expect(find.text('Present'), findsOneWidget);
          expect(find.text('Excused'), findsNothing);
        }
        Navigator.of(tester.element(find.text('Teacher'))).pop();
        await tester.pumpAndSettle();
      }

      await checkJournal(offline: false);
      await tester.pumpWidget(const SizedBox());
      AaId.reset();
      await AaId.initialize();
      server.failure = 503;
      await open();
      expect(find.text('33%'), findsOneWidget);
      expect(find.textContaining('Saved on device'), findsWidgets);
      await checkJournal(offline: true);
      server.failure = 403;
      await tester.tap(find.text('Retry').first);
      await settleNetwork(tester);
      expect(find.text('33%'), findsNothing);
      final cache = AcademicCache(server.base);
      expect(await cache.load(cache.scope!), isEmpty);
      expect(await cache.journals(cache.scope!), isEmpty);
    },
  );

  test('course logs match year and part, preserve tutoring logs and empty oneof marks', () async {
    final server = _Service();
    addTearDown(server.close);
    final api = PulseApi(server: server);
    addTearDown(api.close);
    const cookie = PulseApi.linkedSession;
    final plan = await api.studyPlan(cookie, (id: 's', label: ''));
    final subjects = plan.terms.single.subjects;
    final log = subjects.first.logs.single;
    expect(log.counts, (present: 1, excused: 1, total: 3));
    final history = await api.classVisits(cookie, 's', log);
    expect(server.request, [
      ...t(1, 's'),
      ...t(2, 'd'),
      ...f(4, [...t(1, 'y'), ...t(2, 'p')]),
    ]);
    expect(history.lessons.first.teacher, 'Teacher');
    expect(history.lessons.first.author, 'Author');
    expect(history.lessons.first.subgroups, [1, 2]);
    expect(history.lessons.first.location, 'V-78');
    expect(
      history.lessons.first.markedLesson,
      DateTime.utc(2026, 9, 25, 14, 20),
    );
    expect(history.lessons.map((row) => row.status), [
      VisitStatus.present,
      VisitStatus.excused,
      VisitStatus.absent,
      VisitStatus.unknown,
    ]);
    await api.classVisits(cookie, 's', subjects.last.logs.single);
    expect(server.request, [...t(1, 's'), ...t(2, 't'), ...t(3, 'j')]);
  });
  testWidgets(
    'a temporary failure preserves attendance but a denial clears it',
    (tester) async {
      final server = _Service();
      addTearDown(server.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: AcademicPage(
            attendance: true,
            server: server,
            session: null,
            onSession: (_) => fail('unexpected login'),
          ),
        ),
      );
      await settleNetwork(tester);
      expect(find.text('33%'), findsOneWidget);
      server.failure = 503;
      final label = MaterialLocalizations.of(
        tester.element(find.byType(AcademicPage)),
      ).refreshIndicatorSemanticLabel;
      await tester.tap(find.byTooltip(label));
      await settleNetwork(tester);
      expect(find.textContaining('Showing previous results'), findsOneWidget);
      expect(find.text('33%'), findsOneWidget);
      server.failure = 403;
      await tester.tap(find.byTooltip(label));
      await settleNetwork(tester);
      expect(find.text('33%'), findsNothing);
    },
  );
  for (final journal in [true, false]) {
    testWidgets(
      'open lesson records from ${journal ? "attendance" : "grades"} without another login',
      (tester) async {
        final server = _Service();
        addTearDown(server.close);
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: AcademicPage(
              attendance: journal,
              server: server,
              session: null,
              onSession: (_) => fail('unexpected sign-in'),
            ),
          ),
        );
        await settleNetwork(tester);
        if (journal) {
          expect(find.text('33%'), findsOneWidget);
          expect(find.text('Based on 1 of 2 class registers.'), findsOneWidget);
        }
        final link = find
            .text(journal ? 'Physics' : 'Attendance history')
            .first;
        await tester.ensureVisible(link);
        await tester.pumpAndSettle();
        await tester.tap(link);
        await settleNetwork(tester);
        expect(
          server.calls.last,
          'GetStudentAttendancesOfDisciplineInVisitingLog',
        );
        expect(find.text('Present'), findsOneWidget);
        expect(find.text('Excused'), findsOneWidget);
        expect(find.text('Teacher'), findsOneWidget);
        expect(find.textContaining('Recorded by'), findsOneWidget);
        await tester.drag(find.byType(ListView).last, const Offset(0, -510));
        await tester.pumpAndSettle();
        expect(find.text('Absent'), findsOneWidget);
        await tester.drag(find.byType(ListView).last, const Offset(0, 600));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Compact'));
        await tester.pumpAndSettle();
        expect(find.text('Teacher'), findsNothing);
        expect(find.text('Present'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
