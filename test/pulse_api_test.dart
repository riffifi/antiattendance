import 'dart:typed_data';

import 'package:antiattendance/pulse_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

List<int> frame(List<int> message) => [
  0,
  0,
  0,
  0,
  message.length,
  ...message,
  0x80,
  0,
  0,
  0,
  16,
  ...'grpc-status: 0\r\n'.codeUnits,
];

void main() {
  test('current term ratings survive without a final exam mark', () async {
    List<int> field(int n, List<int> data) => [n * 8 + 2, data.length, ...data];
    final score = ByteData(8)..setFloat64(0, 42.5, Endian.little);
    final subject = [
      ...field(1, [
        ...field(1, [65]),
        ...field(2, 'Math'.codeUnits),
      ]),
      ...field(2, field(1, [66])),
    ];
    final plan = [
      ...field(1, [8, 2, ...field(2, subject)]),
      16,
      2,
    ];
    final rating = [
      ...field(1, [66]),
      ...field(4, [17, ...score.buffer.asUint8List()]),
      40,
      100,
    ];
    final api = PulseApi(
      client: MockClient((request) async {
        final message =
            request.url.path.endsWith('GetStudentTermPlansWithDisciplines')
            ? plan
            : field(1, field(3, field(4, rating)));
        return http.Response.bytes(frame(message), 200);
      }),
    );
    addTearDown(api.close);
    final result = await api.studyPlan('.AspNetCore.Cookies=session', (
      id: 'student',
      label: 'Group A',
    ));
    expect(result.scoresFailed, isFalse);
    final course = result.terms.single.subjects.single;
    expect(course.grades, isEmpty);
    expect(course.ratings.single.score, 42.5);
    expect(course.ratings.single.maximum, 100);
  });
  test(
    'booking changes require valid times and confirmed Pulse responses',
    () async {
      final calls = <String>[];
      final api = PulseApi(
        client: MockClient((request) async {
          final method = request.url.pathSegments.last;
          calls.add(method);
          expect(request.followRedirects, isFalse);
          final bytes = switch (method) {
            'GetEquipmentModels' => [10, 8, 10, 1, 65, 18, 1, 66, 64, 1],
            'ReserveEquipment' => [10, 3, 10, 1, 67],
            'GetMyReservations' => [10, 5, 10, 1, 67, 40, 1],
            'CancelReservation' => [8, 1],
            _ => throw StateError(method),
          };
          return http.Response.bytes(frame(bytes), 200);
        }),
      );
      addTearDown(api.close);
      const cookie = '.AspNetCore.Cookies=session';
      final model = (await api.equipment(cookie, '')).items.single;
      final start = DateTime.now().toUtc().add(const Duration(days: 1));
      await expectLater(
        api.reserve(cookie, model, start, start),
        throwsFormatException,
      );
      expect(
        await api.reserve(
          cookie,
          model,
          start,
          start.add(const Duration(hours: 1)),
        ),
        isTrue,
      );
      final booking = (await api.bookings(cookie, '')).items.single;
      expect(await api.cancelBooking(cookie, booking), isTrue);
      expect(calls, [
        'GetEquipmentModels',
        'ReserveEquipment',
        'GetMyReservations',
        'CancelReservation',
      ]);
    },
  );
  test('student plan keeps repeated grades and semesters', () async {
    List<int> field(int id, List<int> bytes) => [
      id * 8 + 2,
      bytes.length,
      ...bytes,
    ];
    final course = field(2, [
      ...field(1, field(2, 'Physics'.codeUnits)),
      ...field(2, [
        ...field(3, field(2, '4'.codeUnits)),
        ...field(3, field(2, '5'.codeUnits)),
      ]),
    ]);
    final responses = {
      'GetMeInfo': field(1, field(1, field(1, 'me'.codeUnits))),
      'GetStudentsOfHuman': field(1, field(1, field(2, 'student'.codeUnits))),
      'GetStudentTermPlansWithDisciplines': [
        ...field(1, [8, 1, ...course]),
        ...field(1, [8, 2]),
        16,
        2,
      ],
      'GetStudentDebtRetakes': field(1, [
        ...field(2, 'Physics'.codeUnits),
        ...field(3, field(3, 'A-101'.codeUnits)),
      ]),
    };
    final api = PulseApi(
      client: MockClient((request) async {
        expect(request.url.host, 'pulse.mirea.ru');
        expect(request.followRedirects, isFalse);
        return http.Response.bytes(
          frame(responses[request.url.pathSegments.last]!),
          200,
        );
      }),
    );
    addTearDown(api.close);
    const cookie = '.AspNetCore.Cookies=session';
    final student = (await api.students(cookie)).single;
    expect(student.id, 'student');
    final plan = await api.studyPlan(cookie, student);
    expect(plan.current, 2);
    expect(plan.terms.length, 2);
    expect(plan.terms.first.subjects.single.grades, ['4', '5']);
    expect((await api.retakes(cookie)).single.place, 'A-101');
  });
  test('accepts only a Pulse attendance token', () {
    expect(
      attendanceTokenFromQr(
        'https://pulse.mirea.ru/lessons/visiting-logs/self-approve?token=abc',
      ),
      'abc',
    );
    expect(
      () => attendanceTokenFromQr('https://evil.example/?token=abc'),
      throwsFormatException,
    );
    expect(
      () => attendanceTokenFromQr('https://pulse.mirea.ru/?token=a&token=b'),
      throwsFormatException,
    );
  });

  test('validates a chunked Pulse session', () {
    expect(
      pulseSessionCookie({
        '.AspNetCore.Cookies': 'chunks-1',
        '.AspNetCore.CookiesC1': 'abc',
      }),
      '.AspNetCore.Cookies=chunks-1; .AspNetCore.CookiesC1=abc',
    );
    expect(
      () => pulseSessionCookie({'.AspNetCore.Cookies': 'chunks-2'}),
      throwsFormatException,
    );
  });

  test(
    'sends protobuf token with separate session and decodes approval',
    () async {
      final client = MockClient((request) async {
        expect(
          request.url.path,
          '/rtu_tc.attendance.api.AttendanceService/SelfApproveAttendanceThroughQRCode',
        );
        expect(request.headers['cookie'], '.AspNetCore.Cookies=session');
        expect(request.bodyBytes.sublist(5), [10, 3, 97, 98, 99]);
        // approved { lessonId: "id" }
        return http.Response.bytes(frame([18, 4, 10, 2, 105, 100]), 200);
      });
      final api = PulseApi(client: client);
      final result = await api.approve('abc', '.AspNetCore.Cookies=session');
      expect(result.state, ApprovalState.approved);
      expect(result.lessonId, 'id');
      api.close();
    },
  );

  test('reports the campus-presence restriction', () {
    final result = decodeApproval(Uint8List.fromList([10, 2, 8, 5]));
    expect(result.state, ApprovalState.rejected);
    expect(result.message, contains('кампусе'));
  });

  test('treats a login redirect as an expired session', () async {
    final client = MockClient((request) async {
      expect(request.followRedirects, isFalse);
      return http.Response('', 302, headers: {'location': '/api/auth/login'});
    });
    final api = PulseApi(client: client);
    await expectLater(
      api.approve('abc', '.AspNetCore.Cookies=expired'),
      throwsA(
        isA<PulseApiException>().having(
          (error) => error.message,
          'message',
          contains('Сессия истекла'),
        ),
      ),
    );
    api.close();
  });
}
