import 'dart:convert';

import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/pulse_api.dart';
import 'package:antiattendance/schedule_changes_page.dart';
import 'package:antiattendance/server_sessions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'pulse_api_test.dart' show frame;
import 'pulse_inbox_test.dart' show f, t;
import 'server_workspace_test.dart' show settleNetwork;

List<int> ref(int type) => f(1, [8, type, 16, 7]);
List<int> record(int type) =>
    f(1, [...ref(type), ...t(2, type == 1 ? 'Test group' : 'Room 101'), 32, 1]);

class _Server extends SessionServerClient {
  _Server() : super('https://aa.example');
  final calls = <String>[];
  final writes = <List<int>>[];
  bool removed = false, reviewed = false, broken = false;
  @override
  Future<http.StreamedResponse> studentService(
    String operation,
    List<int> data,
  ) async {
    calls.add(operation);
    final body = data.sublist(5);
    if (operation == 'UpdateSubscribedSchedules') {
      writes.add(body);
      removed = true;
    }
    if (operation == 'AcceptScheduleUpdates') {
      writes.add(body);
      reviewed = true;
    }
    final response = switch (operation) {
      'GetSubscribedSchedules' =>
        broken
            ? f(1, t(2, 'Invalid'))
            : [if (!removed) ...record(1), ...record(3)],
      'UpdateSubscribedSchedules' || 'AcceptScheduleUpdates' => [8, 1],
      'GetPersonalScheduleUpdates' =>
        reviewed
            ? f(2, [])
            : f(1, [
                ...f(1, [
                  ...f(1, [8, 1, 16, 2, 24, 1]),
                  ...f(2, [
                    ...f(1, [
                      ...t(1, 'Math'),
                      ...t(5, '101'),
                      56,
                      156,
                      4,
                      64,
                      246,
                      4,
                    ]),
                    ...f(2, [...t(1, 'Math'), ...t(5, '202')]),
                  ]),
                ]),
                ...f(2, [
                  ...f(1, [
                    ...f(1, [8, 60]),
                    ...f(2, [8, 120]),
                  ]),
                  ...f(2, f(2, t(3, 'Exam'))),
                ]),
                ...t(3, 'rev1'),
              ]),
      _ => throw StateError(operation),
    };
    return http.StreamedResponse(Stream.value(frame(response)), 200);
  }
}

void main() {
  late _Server server;
  late PulseApi api;
  const cookie = PulseApi.linkedSession;
  const group = (type: 1, id: 7);
  setUp(() {
    server = _Server();
    api = PulseApi(server: server);
  });
  tearDown(() {
    api.close();
    server.close();
  });
  test('preserves room sharing a group id and verifies replacement', () async {
    final rows = await api.watch(cookie, group, false);
    expect(rows.single.key, (type: 3, id: 7));
    expect(server.writes, [ref(3)]);
    expect(server.calls, [
      'GetSubscribedSchedules',
      'UpdateSubscribedSchedules',
      'GetSubscribedSchedules',
    ]);
    await api.watch(cookie, group, false);
    expect(server.writes, hasLength(1));
  });
  test('invalid list cannot overwrite subscriptions', () async {
    server.broken = true;
    await expectLater(api.watch(cookie, group, false), throwsFormatException);
    expect(server.writes, isEmpty);
  });
  test('search uses the public Pulse directory without credentials', () async {
    final search = PulseApi(
      client: MockClient((request) async {
        expect(request.url.host, pulseHost);
        expect(request.url.queryParameters['match'], '101');
        expect(request.headers.containsKey('cookie'), isFalse);
        return http.Response(
          jsonEncode({
            'data': [
              {'id': 605, 'scheduleTarget': 3, 'targetTitle': 'B-101'},
            ],
          }),
          200,
        );
      }),
    );
    addTearDown(search.close);
    expect((await search.findSchedules(' 101 ')).single.key, (
      type: 3,
      id: 605,
    ));
  });
  test('weekly slots and dated changes use distinct time encodings', () async {
    final rev = await api.revision(cookie, group);
    expect(rev.changes.first.before, contains('09:00–10:30'));
    expect(rev.changes.first.after, contains('202'));
    expect(rev.changes.last.start, DateTime.utc(1970, 1, 1, 3, 1));
    expect(rev.changes.last.after, 'Exam');
    expect(server.writes, isEmpty);
    await api.acknowledge(cookie, group, rev.snapshot);
    expect(server.writes, [
      [...ref(1), ...t(2, 'rev1')],
    ]);
    expect((await api.revision(cookie, group)).changes, isEmpty);
  });
  testWidgets('review only marks the displayed revision on explicit tap', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ScheduleChangesPage(
          server: server,
          session: null,
          onSession: (_) => fail('Unexpected login'),
        ),
      ),
    );
    await settleNetwork(tester);
    await tester.tap(find.text('Test group'));
    await settleNetwork(tester);
    expect(find.textContaining('09:00'), findsOneWidget);
    expect(server.writes, isEmpty);
    final mark = find.text('Mark as reviewed');
    await tester.ensureVisible(mark);
    await tester.pumpAndSettle();
    await tester.tap(mark);
    await settleNetwork(tester);
    expect(server.writes, [
      [...ref(1), ...t(2, 'rev1')],
    ]);
    expect(find.text('Test group'), findsOneWidget);
  });
}
