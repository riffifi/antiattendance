import 'package:antiattendance/academic_group_page.dart';
import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/pulse_api.dart';
import 'package:antiattendance/server_sessions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import 'pulse_api_test.dart' show frame;
import 'pulse_inbox_test.dart' show f, t;
import 'server_workspace_test.dart' show settleNetwork;

class _GroupService extends SessionServerClient {
  _GroupService() : super('https://aa.example');
  bool hidden = false, wrong = false;
  @override
  Future<http.StreamedResponse> studentService(
    String operation,
    List<int> data,
  ) async {
    final request = data.sublist(5);
    if (operation == 'GetRelevantAcademicGroupsOfHuman') {
      expect(request, t(1, 'owner'));
    }
    if (operation == 'GetAcademicGroupInfo') expect(request, t(1, 'g1'));
    final body = switch (operation) {
      'GetMeInfo' => f(1, f(1, t(1, 'owner'))),
      'GetRelevantAcademicGroupsOfHuman' => f(1, [
        ...t(1, 'g1'),
        ...t(2, 'CS-01'),
        ...t(3, 'AX-01'),
      ]),
      'GetAcademicGroupInfo' => [
        ...t(1, wrong ? 'g2' : 'g1'),
        ...f(4, [
          ...f(1, [...t(2, 'Alice'), ...t(3, 'Smith')]),
          ...f(2, t(1, 'a@example.org')),
        ]),
        ...f(5, [...t(2, 'Applied maths'), ...f(3, t(1, '01'))]),
        ...f(6, t(2, 'Department')),
        ...f(11, t(2, 'Department')),
        ...f(9, f(2, f(1, t(1, 'B-2')))),
        if (hidden)
          ...f(8, [])
        else
          ...f(7, [
            for (final name in ['Zoe', 'Ann'])
              ...f(1, [...t(2, 'private'), ...f(4, t(2, name))]),
          ]),
      ],
      _ => throw StateError(operation),
    };
    return http.StreamedResponse(Stream.value(frame(body)), 200);
  }
}

void main() {
  late _GroupService service;
  late PulseApi api;
  setUp(() {
    service = _GroupService();
    api = PulseApi(server: service);
  });
  tearDown(() {
    api.close();
    service.close();
  });
  test('group info is bound to the selected group and distinguishes a withheld roster', () async {
    const cookie = PulseApi.linkedSession;
    final group = (await api.studyGroups(cookie)).single;
    expect(group.number, 'AX-01');
    final data = await api.groupInfo(cookie, group);
    expect(data.program, '01 · Applied maths');
    expect(data.office, 'B-2');
    expect(data.curator, 'Smith Alice\na@example.org');
    expect(data.departments, ['Department']);
    expect(data.students, ['Ann', 'Zoe']);
    service.hidden = true;
    expect((await api.groupInfo(cookie, group)).students, isNull);
    service.wrong = true;
    await expectLater(api.groupInfo(cookie, group), throwsFormatException);
  });
  testWidgets(
    'group search on narrow displays never shows peer registration numbers',
    (tester) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: AcademicGroupPage(
            server: service,
            session: null,
            onSession: (_) => fail('unexpected login'),
          ),
        ),
      );
      await settleNetwork(tester);
      expect(find.text('CS-01'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -510));
      await tester.pumpAndSettle();
      expect(find.text('private'), findsNothing);
      expect(find.text('Zoe'), findsOneWidget);
      await tester.enterText(find.byType(EditableText).last, 'ANN');
      await tester.pumpAndSettle();
      expect(find.text('Zoe'), findsNothing);
      expect(find.text('Ann'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
