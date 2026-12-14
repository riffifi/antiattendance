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
}
