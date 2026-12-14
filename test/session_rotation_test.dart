import 'dart:convert';

import 'package:antiattendance/aa_id.dart';
import 'package:antiattendance/server_sessions.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'aa_id_test.dart' show grant, json;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    AaId.reset();
    FlutterSecureStorage.setMockInitialValues({});
    await AaId.initialize();
    await AaId.acceptLogin(
      defaultAaIdUrl,
      AaIdSession.fromServer(grant('one', 'refresh-one')),
    );
  });
  tearDown(AaId.reset);
  test('foreground adopts the token already rotated by a worker', () async {
    await const FlutterSecureStorage().write(
      key: 'aa_id_session_v1',
      value: jsonEncode(grant('two', 'refresh-two')),
    );
    AaId.httpClient = () =>
        MockClient((_) async => fail('Cannot reuse old token'));
    expect(await AaId.refreshAccessToken(), 'two');
    expect(AaId.session!.refreshToken, 'refresh-two');
  });
  test('stale rejection does not rotate a newer grant', () async {
    var count = 0;
    AaId.httpClient = () => MockClient((_) async {
      count++;
      return json(grant('two', 'refresh-two'));
    });
    await AaId.refreshAccessToken();
    await AaId.rejected(authorization: 'Bearer one');
    expect(count, 1);
  });
  test('network filter HTML does not log the user out', () async {
    AaId.httpClient = () =>
        MockClient((_) async => http.Response('<html>Unavailable</html>', 403));
    await expectLater(AaId.refreshAccessToken(), throwsFormatException);
    expect(AaId.signedIn, isTrue);
  });
  for (final read in [true, false]) {
    test('renew and retry only reads, read=$read', () async {
      var requests = 0;
      AaId.httpClient = () =>
          MockClient((_) async => json(grant('two', 'refresh-two')));
      final client = SessionServerClient(
        'https://aa.example',
        client: MockClient((request) async {
          requests++;
          if (requests == 1) {
            return http.Response('', 401, headers: {'x-aaid-required': '1'});
          }
          expect(request.headers['authorization'], 'Bearer two');
          return json({'groups': []});
        }),
      );
      addTearDown(client.close);
      if (read) {
        await client.groups();
      } else {
        await expectLater(
          client.studentService('AcceptScheduleUpdates', [0, 0, 0, 0, 0]),
          throwsA(isA<http.ClientException>()),
        );
      }
      expect(requests, read ? 2 : 1);
      expect(AaId.session!.accessToken, 'two');
    });
  }
}
