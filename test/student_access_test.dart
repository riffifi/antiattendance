import 'package:antiattendance/aa_id.dart';
import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/pulse_inbox_page.dart';
import 'package:antiattendance/server_login_page.dart';
import 'package:antiattendance/server_sessions.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'server_workspace_test.dart' show settleNetwork;
import 'server_contract_test.dart' show response, tokenGrant;
import 'pulse_api_test.dart' show frame;

void main() {
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    AaId.reset();
    await AaId.acceptLogin(
      defaultAaIdUrl,
      AaIdSession.fromServer(tokenGrant()),
    );
  });
  tearDown(AaId.reset);
  Future<List<String?>> open(
    WidgetTester tester,
    int status, {
    int failures = 1,
  }) async {
    final tokens = <String?>[];
    final server = SessionServerClient(
      'https://aa.example',
      client: MockClient((request) async {
        tokens.add(request.headers['authorization']);
        if (tokens.length <= failures) return response({}, status);
        return http.Response.bytes(frame([]), 200);
      }),
    );
    addTearDown(server.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: PulseInboxPage(
          forms: false,
          server: server,
          session: null,
          onSession: (_) => fail('Must keep linked AA ID'),
        ),
      ),
    );
    if (status == 409 || status == 503) {
      for (int i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
    }
    await settleNetwork(tester);
    return tokens;
  }

  for (final status in [409, 503]) {
    testWidgets('transient HTTP $status recovers without login', (
      tester,
    ) async {
      final tokens = await open(tester, status);
      expect(tokens, ['Bearer access', 'Bearer access']);
      expect(find.text('No records'), findsOneWidget);
      expect(find.text('Reconnect MIREA'), findsNothing);
    });
  }
  test('never replay a write or override Retry-After', () async {
    int calls = 0;
    final server = SessionServerClient(
      'https://aa.example',
      client: MockClient((request) async {
        calls++;
        return http.Response(
          '{}',
          409,
          headers: {if (calls > 1) 'retry-after': '30'},
        );
      }),
    );
    addTearDown(server.close);
    await server.studentService('UpdateSubscribedCategories', []);
    expect(calls, 1);
    await server.studentService('GetNotifications', []);
    expect(calls, 2);
  });
  test('a sign-out during a failed read cancels the retry', () async {
    int calls = 0;
    final server = SessionServerClient(
      'https://aa.example',
      client: MockClient((request) async {
        calls++;
        AaId.reset();
        return response({}, 409);
      }),
    );
    addTearDown(server.close);
    await expectLater(
      server.studentService('GetNotifications', []),
      throwsA(isA<http.ClientException>()),
    );
    expect(calls, 1);
  });
  testWidgets('retry the same Pulse grant without opening login', (
    tester,
  ) async {
    final tokens = await open(tester, 409, failures: 2);
    await tester.tap(find.text('Retry'));
    await settleNetwork(tester);
    expect(tokens.length, 3);
    expect(tokens.first, tokens.last);
    expect(find.byType(ServerLoginPage), findsNothing);
    expect(find.text('No records'), findsOneWidget);
  });
  testWidgets(
    'expired university link reconnects to AA ID once and reloads the inbox',
    (tester) async {
      var claims = 0;
      AaId.httpClient = () => MockClient((r) async {
        if (r.url.path.endsWith('/claim')) {
          claims++;
          return response({
            ...tokenGrant(),
            'session_id': 'new',
            'access_token': 'fresh',
          });
        }
        if (r.method == 'POST') {
          return response({'id': 'job', 'token': 'one-use'});
        }
        return response({'status': 'complete'});
      });
      final tokens = await open(tester, 409, failures: 2);
      expect(find.text('Sign in to Pulse'), findsNothing);
      await tester.tap(find.text('Reconnect MIREA'));
      await settleNetwork(tester);
      await settleNetwork(tester);
      expect(claims, 1);
      expect(find.byType(ServerLoginPage), findsNothing);
      expect(tokens, ['Bearer access', 'Bearer access', 'Bearer fresh']);
      expect(find.text('No records'), findsOneWidget);
    },
  );
  for (final status in [404, 502]) {
    testWidgets('HTTP $status keeps AA ID and allows a linked retry', (
      tester,
    ) async {
      final tokens = await open(tester, status);
      expect(find.text('Reconnect MIREA'), findsNothing);
      expect(
        find.textContaining('needs an update'),
        status == 404 ? findsOneWidget : findsNothing,
      );
      await tester.tap(find.text('Retry'));
      await settleNetwork(tester);
      expect(tokens, ['Bearer access', 'Bearer access']);
      expect(find.text('No records'), findsOneWidget);
    });
  }
}
