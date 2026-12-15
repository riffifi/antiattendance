import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/pulse_api.dart';
import 'package:antiattendance/pulse_inbox_page.dart';
import 'package:antiattendance/server_sessions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'pulse_api_test.dart' show frame;
import 'server_workspace_test.dart' show settleNetwork;

List<int> f(int id, List<int> v) => [id * 8 + 2, v.length, ...v];
List<int> t(int id, String value) => f(id, value.codeUnits);

class _Gateway extends SessionServerClient {
  _Gateway() : super('https://aa.example');
  final calls = <String>[];
  final bodies = <List<int>>[];
  String? failOperation;
  int status = 503;
  @override
  Future<http.StreamedResponse> studentService(
    String operation,
    List<int> data,
  ) async {
    calls.add(operation);
    final body = data.sublist(5);
    bodies.add(body);
    if (operation == failOperation) {
      return http.StreamedResponse(Stream.value(const <int>[]), status);
    }
    final reply = switch (operation) {
      'GetAvailableCategories' => f(1, [
        ...t(1, 'cat'),
        ...t(2, 'News'),
        ...f(4, [16, 1]),
        ...f(6, [8, 1]),
      ]),
      'UpdateSubscribedCategories' => [8, 1],
      'GetNotifications' => [
        ...f(1, [
          ...t(1, body.isEmpty ? 'a' : 'b'),
          ...t(2, 'Study'),
          ...t(3, body.isEmpty ? 'New grades' : 'Semester'),
          ...t(4, 'See study plan'),
          ...f(5, t(1, 'https://example.com')),
          if (body.isNotEmpty) ...[56, 1],
        ]),
        if (body.isEmpty) ...f(2, t(1, 'next')),
      ],
      'ReadNotifications' => <int>[],
      'GetMeInfo' => f(1, f(1, t(1, 'owner'))),
      'GetStudentsOfHuman' => f(1, f(1, t(2, 'student'))),
      'GetApplications' => f(1, [
        ...t(1, 'a'),
        16,
        21,
        24,
        4,
        ...f(5, t(2, 'Enrollment certificate')),
      ]),
      'GetOneApplicationInfo' => [
        ...f(1, t(1, 'a')),
        ...f(2, [...f(1, t(2, 'Faculty')), ...f(5, f(1, t(2, 'Physics')))]),
        ...f(2, [
          ...f(1, [...t(2, 'Hidden'), 32, 1]),
          ...f(4, f(1, t(2, 'Internal'))),
        ]),
        ...f(2, [
          ...f(1, [
            ...t(2, 'Language'),
            ...f(6, [...t(1, 'en'), ...t(2, 'English')]),
          ]),
          ...f(3, f(1, t(2, 'en'))),
        ]),
      ],
      _ => throw StateError(operation),
    };
    return http.StreamedResponse(Stream.value(frame(reply)), 200);
  }
}

void main() {
  test('category changes keep locked values and reject edits to mandatory channels', () async {
    final server = _Gateway();
    addTearDown(server.close);
    final api = PulseApi(server: server);
    addTearDown(api.close);
    await api.updateDelivery(PulseApi.linkedSession, {
      ('cat', DeliveryChannel.email): true,
    });
    expect(server.calls.last, 'UpdateSubscribedCategories');
    expect(server.bodies.last, f(1, [...t(1, 'cat'), 16, 1, 32, 1]));
    await expectLater(
      api.updateDelivery(PulseApi.linkedSession, {
        ('cat', DeliveryChannel.push): false,
      }),
      throwsFormatException,
    );
    expect(
      server.calls.where((s) => s == 'UpdateSubscribedCategories'),
      hasLength(1),
    );
  });

  Future<_Gateway> show(
    WidgetTester tester,
    bool forms, {
    _Gateway? gateway,
  }) async {
    final server = gateway ?? _Gateway();
    addTearDown(server.close);
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: PulseInboxPage(
          forms: forms,
          session: null,
          server: server,
          onSession: (_) => fail('unexpected login'),
        ),
      ),
    );
    await settleNetwork(tester);
    return server;
  }

  testWidgets(
    'linked inbox paginates and marks a message without opening a URL',
    (tester) async {
      final server = await show(tester, false);
      expect(find.text('New grades'), findsOneWidget);
      await tester.tap(find.text('Load more'));
      await settleNetwork(tester);
      expect(server.bodies.last, f(1, t(1, 'next')));
      expect(find.text('Semester'), findsOneWidget);
      await tester.tap(find.text('Mark as read'));
      await settleNetwork(tester);
      expect(server.calls.last, 'ReadNotifications');
      expect(server.bodies.last, t(1, 'a'));
      expect(find.text('Mark as read'), findsNothing);
    },
  );
  testWidgets('linked forms show status and user-facing answers only', (
    tester,
  ) async {
    final server = await show(tester, true);
    expect(server.bodies.last, t(1, 'student'));
    expect(find.textContaining('Completed'), findsOneWidget);
    await tester.tap(find.text('Enrollment certificate'));
    await settleNetwork(tester);
    expect(server.bodies.last, t(1, 'a'));
    expect(find.text('Physics'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    expect(find.text('Internal'), findsNothing);
  });
  testWidgets('MFC denial clears previously loaded applications', (
    tester,
  ) async {
    final server = await show(tester, true);
    expect(find.text('Enrollment certificate'), findsOneWidget);
    server.failOperation = 'GetApplications';
    server.status = 403;
    await tester.tap(find.byTooltip('Refresh'));
    await settleNetwork(tester);
    expect(find.text('Enrollment certificate'), findsNothing);
    expect(find.textContaining('Pulse denied'), findsOneWidget);
  });
  testWidgets('MFC denial is distinct from expired authentication', (
    tester,
  ) async {
    final server = _Gateway()
      ..failOperation = 'GetApplications'
      ..status = 403;
    await show(tester, true, gateway: server);
    expect(find.textContaining('Pulse denied access'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });
  testWidgets('MFC request failures show the sanitized Pulse HTTP status', (
    tester,
  ) async {
    final server = _Gateway()..failOperation = 'GetApplications';
    await show(tester, true, gateway: server);
    expect(find.text('Pulse returned HTTP 503.'), findsOneWidget);
    expect(find.text('Could not load records.'), findsOneWidget);
  });
  test('bulk read explicitly includes earlier notices', () async {
    final server = _Gateway();
    addTearDown(server.close);
    final api = PulseApi(server: server);
    addTearDown(api.close);
    await api.readNotice(PulseApi.linkedSession, 'a', earlier: true);
    expect(server.bodies.single, [...t(1, 'a'), 16, 1]);
  });
}
