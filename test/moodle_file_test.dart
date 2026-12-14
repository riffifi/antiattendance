import 'dart:typed_data';

import 'package:antiattendance/moodle_report.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const host = 'https://online-edu.mirea.ru';
  const path = '/pluginfile.php/33/mod_resource/content/0/week%201.pdf';
  final resource = Uri.parse(
    '$host/mod/resource/view.php?id=312&token=discard',
  );
  Future<String> session(Uri u) async {
    expect(u.host, 'online-edu.mirea.ru');
    return 'MoodleSession=test';
  }

  test('course files are scoped to supported Moodle attachments', () {
    expect(
      activityFiles([
        '$host$path?forcedownload=1',
        '$host$path',
        'https://other.example$path',
        '$host/login/index.php',
        '$host$path.docx',
      ]),
      [Uri.parse('$host$path')],
    );
    expect(
      courseFileKind([137, 80, 78, 71, 13, 10, 26, 10]),
      CourseFileKind.image,
    );
    expect(courseFileKind('<html>login</html>'.codeUnits), isNull);
    expect(courseFileKind('%PDF-1.6'.codeUnits), CourseFileKind.pdf);
  });
  for (final embed in [false, true]) {
    test(
      'read a Moodle resource without exposing cookies to redirects (embedded=$embed)',
      () async {
        final requests = <Uri>[];
        final client = MockClient((request) async {
          requests.add(request.url);
          expect(request.headers['cookie'], 'MoodleSession=test');
          expect(request.followRedirects, isFalse);
          if (requests.length == 1) {
            return embed
                ? http.Response(
                    '<main id="region-main"><object data="$path"></object></main>',
                    200,
                  )
                : http.Response('', 303, headers: {'location': path});
          }
          return http.Response.bytes('%PDF-1.6'.codeUnits, 200);
        });
        addTearDown(client.close);
        expect(
          await readCourseFile(client, resource, session),
          '%PDF-1.6'.codeUnits,
        );
        expect(requests.map((v) => v.toString()), [
          '$host/mod/resource/view.php?id=312',
          '$host$path',
        ]);
      },
    );
  }
  test(
    'reject sign-in pages and off-site redirects without a second request',
    () async {
      for (final response in [
        http.Response('Sign in', 200),
        http.Response(
          '',
          302,
          headers: {'location': 'https://example.org$path'},
        ),
        http.Response('', 302, headers: {'location': '/login/index.php'}),
        http.Response('', 403),
      ]) {
        int calls = 0;
        final client = MockClient((r) async {
          calls++;
          return response;
        });
        addTearDown(client.close);
        await expectLater(
          readCourseFile(client, resource, session),
          throwsFormatException,
        );
        expect(calls, 1);
      }
    },
  );
  test('stop when streamed data exceeds the limit', () async {
    final client = MockClient.streaming(
      (r, b) async => http.StreamedResponse(
        Stream.fromIterable([
          Uint8List(24 * 1024 * 1024),
          [1],
        ]),
        200,
      ),
    );
    addTearDown(client.close);
    await expectLater(
      readCourseFile(client, resource, session),
      throwsFormatException,
    );
  });
}
