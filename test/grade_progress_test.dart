import 'dart:typed_data';

import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/frontend/dashboard_card.dart';
import 'package:antiattendance/grade_progress.dart';
import 'package:antiattendance/pulse_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'pulse_api_test.dart' show frame;
import 'pulse_inbox_test.dart' show t, f;

List<int> decimal(int n, double value) => [
  8 * n + 1,
  ...(ByteData(8)..setFloat64(0, value, Endian.little)).buffer.asUint8List(),
];
Future<Rating> getRating() async {
  final plan = f(1, [
    8,
    3,
    ...f(2, [
      ...f(1, [...t(1, 'd'), ...t(2, 'Math')]),
      ...f(2, [
        ...t(1, 'a'),
        ...f(2, [
          ...f(2, [48, 3]),
          ...f(3, [...t(1, 'e'), ...t(3, 'Exam')]),
          48,
          3,
        ]),
      ]),
    ]),
  ]);
  final rating = [
    ...t(1, 'a'),
    ...f(2, f(2, [...t(1, 'x'), ...t(2, 'Classwork'), 32, 40])),
    for (final (n, label) in [(80, '5'), (40, '3'), (60, '4')])
      ...f(3, [16, n, ...t(3, label), ...t(5, 'e')]),
    ...f(4, [
      ...f(1, [...t(1, 'x'), ...decimal(2, 21)]),
      ...decimal(2, 39.6),
    ]),
    40,
    120,
    ...decimal(6, 1.43),
    ...decimal(7, 1.43),
  ];
  final api = PulseApi(
    client: MockClient(
      (request) async => http.Response.bytes(
        frame(
          request.url.path.endsWith('GetStudentTermPlansWithDisciplines')
              ? [...plan, 16, 3]
              : f(1, f(3, f(4, rating))),
        ),
        200,
      ),
    ),
  );
  try {
    final data = await api.studyPlan('cookie', (id: 's', label: ''));
    return data.terms.single.subjects.single.ratings.single;
  } finally {
    api.close();
  }
}

void main() {
  test(
    'Pulse thresholds are sorted and category limits are preserved',
    () async {
      final r = await getRating();
      expect(r.period, '3 / 3');
      expect(r.control, 'Exam');
      expect(r.borders.map((b) => b.minimum), [40, 60, 80]);
      expect(r.parts.single.points, 21);
      expect(r.parts.single.limit, 40);
      expect(r.potential, 1.43);
    },
  );
  for (final dark in [false, true]) {
    testWidgets('rating and thresholds on a small phone dark=$dark', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final r = (await tester.runAsync(getRating))!;
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? AppTheme.build(AppThemeMode.dark) : AppTheme.light,
          home: Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                DashboardCard(child: GradeProgress(rating: r, expanded: true)),
              ],
            ),
          ),
        ),
      );
      expect(find.textContaining('+0.4'), findsOneWidget);
      expect(find.textContaining('+1.43 per visit'), findsOneWidget);
      expect(find.text('21 / 40'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_forward_rounded), findsNWidgets(3));
      expect(find.textContaining('Forecast'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
