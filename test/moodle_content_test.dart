import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/campus_design.dart';
import 'package:antiattendance/moodle_report.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const host = 'https://online-edu.mirea.ru';
  final rows = [
    [
      'Week 2',
      'Numbers',
      '',
      [
        ['Slides', '', '$host/mod/page/view.php?id=312&token=discard'],
        ['Quiz', 'Closed', ''],
        ['Assignment', 'Due Friday', '$host/mod/assign/view.php?id=13'],
      ],
    ],
    ['Week 3', '', '$host/course/section.php?id=43', []],
  ];
  test('only read views are retained for the same Moodle site', () {
    expect(
      courseContentUri(courseReportUri('13')!).toString(),
      '$host/course/view.php?id=13',
    );
    expect(
      courseContentUri(
        Uri.parse('https://example.org/grade/report/user/index.php?id=13'),
      ),
      isNull,
    );
    final result = courseSections(rows);
    expect(
      result.first.items.first.link.toString(),
      '$host/mod/page/view.php?id=312',
    );
    expect(result.first.items[1].link, isNull);
    expect(result.first.items.last.link?.query, 'id=13');
    expect(result.last.link?.path, '/course/section.php');
    for (final link in [
      '$host/mod/quiz/startattempt.php?id=1',
      'https://example.org/mod/page/view.php?id=42',
      '$host/mod/quiz/view.php?id=invalid',
      'javascript:void(0)',
    ]) {
      final data = courseSections([
        [
          'Week',
          '',
          '',
          [
            ['Activity', '', link],
          ],
        ],
      ]);
      expect(data.single.items.single.link, isNull);
    }
    expect(() => courseSections(null), throwsFormatException);
    expect(
      () => courseSections([
        [
          'A',
          '',
          '',
          [null],
        ],
      ]),
      throwsFormatException,
    );
  });
  testWidgets(
    'sections collapse, restrictions remain readable and unsupported actions are disabled',
    (tester) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: CampusScaffold(
            scrollBehind: true,
            appBar: const CampusAppBar(title: Text('Course content')),
            body: CourseContents(
              title: 'Mathematics',
              sections: courseSections(rows),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Closed'), findsOneWidget);
      expect(
        tester.widget<ListTile>(find.widgetWithText(ListTile, 'Quiz')).onTap,
        isNull,
      );
      expect(
        tester.widget<ListTile>(find.widgetWithText(ListTile, 'Slides')).onTap,
        isNotNull,
      );
      await tester.tap(find.text('Week 2'));
      await tester.pumpAndSettle();
      expect(find.text('Closed'), findsNothing);
      await tester.tap(find.text('Week 3'));
      await tester.pumpAndSettle();
      expect(find.text('Open section'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
