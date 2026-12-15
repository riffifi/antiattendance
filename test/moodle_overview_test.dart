import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/campus_design.dart';
import 'package:antiattendance/moodle_report.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const host = 'https://online-edu.mirea.ru';
  final rows = [
    [
      'Алгебра',
      '0',
      '15/15',
      '$host/grade/report/user/index.php?id=13&userid=66&group=5',
    ],
    ['Physics', '78,9', '', '$host/course/user.php?mode=grade&id=65&user=77'],
    ['History', '-', '', ''],
  ];
  test('only canonical Moodle course grade links are rebuilt for the signed-in user', () {
    final data = moodleTotals(rows);
    expect(
      data.first.report.toString(),
      '$host/grade/report/user/index.php?id=13',
    );
    expect(
      data[1].report.toString(),
      '$host/grade/report/user/index.php?id=65',
    );
    expect(data.last.report, isNull);
    for (final link in [
      'https://example.org/grade/report/user/index.php?id=12',
      '$host/course/user.php?mode=other&id=5',
      '$host/grade/report/user/index.php?id=0',
    ]) {
      expect(
        moodleTotals([
          ['Course', '55', '', link],
        ]).single.report,
        isNull,
      );
    }
    expect(() => moodleTotals(null), throwsFormatException);
    expect(
      () => moodleTotals([
        ['bad'],
      ]),
      throwsFormatException,
    );
    expect(moodleTotals([]), isEmpty);
  });
  testWidgets(
    'semester totals remain readable and searchable at large text scale',
    (tester) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: CampusScaffold(
            scrollBehind: true,
            appBar: const CampusAppBar(title: Text('My courses')),
            body: MoodleOverview(courses: moodleTotals(rows)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('0'), findsOneWidget);
      expect(find.textContaining('15/15'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), '  АЛГ ');
      await tester.pumpAndSettle();
      expect(find.text('Алгебра'), findsOneWidget);
      expect(find.text('Physics'), findsNothing);
      await tester.enterText(find.byType(EditableText), 'zzzz');
      await tester.pumpAndSettle();
      expect(find.text('No matches found'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close).last);
      await tester.pumpAndSettle();
      expect(find.text('Physics'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'assessment check keeps zero, ignores stale reports and cancels',
    (tester) async {
      final results = <Uri, double?>{};
      final list = [
        for (int i = 1; i <= 3; i++)
          MapEntry(courseReportUri('$i')!, 'Course $i'),
      ];
      late ValueChanged<double?> deliver;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => MoodleControlCheck(
                      courses: list,
                      onResult: (uri, value) => results[uri] = value,
                      reader: (entry, accept) {
                        deliver = accept;
                        return const SizedBox();
                      },
                    ),
                  ),
                ),
                child: const Text('Start'),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(String s) async {
        await tester.tap(find.text(s));
        await tester.pumpAndSettle();
      }

      await tap('Start');
      final stale = deliver;
      deliver(0);
      await tester.pumpAndSettle();
      stale(98);
      expect(find.text('Course 2'), findsOneWidget);
      await tap('Skip');
      expect(find.text('Course 3'), findsOneWidget);
      await tap('Cancel');
      deliver(100);
      expect(results, {list.first.key: 0.0});
      await tap('Start');
      await tap('Skip');
      deliver(null);
      await tester.pumpAndSettle();
      deliver(72.75);
      await tester.pumpAndSettle();
      expect(find.text('Start'), findsOneWidget);
      expect(results, {
        list.first.key: 0.0,
        list[1].key: null,
        list.last.key: 72.75,
      });
    },
  );
  testWidgets('assessment bars distinguish missing totals and zero', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              for (final n in <double?>[null, 0, 45.30, 100])
                MoodleControlBar(percent: n, color: Colors.teal),
            ],
          ),
        ),
      ),
    );
    for (final value in ['No assessment data', '0%', '45.3%', '100%']) {
      expect(find.text(value), findsOneWidget);
    }
    expect(find.byType(LinearProgressIndicator), findsNWidgets(3));
  });
}
