import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/study_language_page.dart';
import 'package:antiattendance/server_sessions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'pulse_api_test.dart' show frame;
import 'pulse_inbox_test.dart' show f, t;
import 'server_workspace_test.dart' show settleNetwork;

class _Service extends SessionServerClient {
  _Service() : super('https://aa.example');
  int language = 1, result = 1, reads = 0;
  bool locked = false, requiredChoice = true;
  final writes = <List<int>>[];
  @override
  Future<http.StreamedResponse> studentService(
    String operation,
    List<int> data,
  ) async {
    final body = data.sublist(5);
    if (operation == 'UpsertStudentLanguage') {
      writes.add(body);
      if (result == 1) language = body.last;
    }
    if (operation == 'GetStudentLanguageState') reads++;
    final response = switch (operation) {
      'GetMeInfo' => f(1, f(1, t(1, 'owner'))),
      'GetStudentsOfHuman' => f(1, f(1, t(2, 'student'))),
      'GetStudentLanguageState' =>
        requiredChoice ? f(2, [8, language, 16, locked ? 0 : 1]) : f(1, []),
      'UpsertStudentLanguage' => [8, result],
      _ => throw StateError(operation),
    };
    return http.StreamedResponse(Stream.value(frame(response)), 200);
  }
}

void main() {
  late _Service server;
  setUp(() => server = _Service());
  tearDown(() => server.close());
  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: StudyLanguagePage(
          server: server,
          session: null,
          onSession: (_) => fail('unexpected login'),
        ),
      ),
    );
    await settleNetwork(tester);
  }

  Future<void> tap(WidgetTester tester, String ru, String en) async {
    final target = find.text(ru).evaluate().isEmpty
        ? find.text(en)
        : find.text(ru);
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await settleNetwork(tester);
  }

  testWidgets('draft is local and save verifies the student language', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, 'Немецкий', 'German');
    expect(server.writes, isEmpty);
    await tap(tester, 'Сохранить', 'Save');
    expect(server.writes, [
      [...t(1, 'student'), 16, 3],
    ]);
    expect(server.reads, 2);
    expect(
      find.text('Язык сохранён').evaluate().length +
          find.text('Language saved').evaluate().length,
      1,
    );
  });
  testWidgets('locked language shows correction contact without controls', (
    tester,
  ) async {
    server.locked = true;
    await open(tester);
    expect(find.textContaining('shovgenin@mirea.ru'), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_unchecked_rounded), findsNothing);
    expect(server.writes, isEmpty);
  });
  testWidgets('failed save retries only the read', (tester) async {
    server.result = 2;
    await open(tester);
    await tap(tester, 'Французский', 'French');
    await tap(tester, 'Сохранить', 'Save');
    await tap(tester, 'Повторить', 'Retry');
    expect(server.writes, hasLength(1));
    expect(server.reads, 2);
  });

  testWidgets(
    'a record without language requirements has no editable options',
    (tester) async {
      server.requiredChoice = false;
      await open(tester);
      expect(
        find.text('No selection required').evaluate().length +
            find.text('Выбор языка не требуется').evaluate().length,
        1,
      );
      expect(find.byIcon(Icons.radio_button_unchecked_rounded), findsNothing);
      expect(server.writes, isEmpty);
    },
  );
  testWidgets('archive response keeps original choice and closes editing', (
    tester,
  ) async {
    server.result = 3;
    await open(tester);
    await tap(tester, 'Китайский', 'Chinese');
    await tap(tester, 'Сохранить', 'Save');
    expect(
      find.text('English').evaluate().length +
          find.text('Английский').evaluate().length,
      1,
    );
    expect(find.byIcon(Icons.radio_button_unchecked_rounded), findsNothing);
    expect(server.writes, hasLength(1));
  });
  testWidgets(
    'language choices stay reachable on narrow screens with large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 600);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester);
      await tap(tester, 'Китайский', 'Chinese');
      await tap(tester, 'Сохранить', 'Save');
      expect(server.language, 5);
      expect(tester.takeException(), isNull);
    },
  );
}
