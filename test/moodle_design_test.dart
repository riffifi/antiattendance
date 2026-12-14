import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/campus_design.dart';
import 'package:antiattendance/moodle_report.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test(
    'progress only reflects a published percentage or unambiguous range',
    () {
      double? value(String grade, String range, [String percent = '']) =>
          markFraction((
            name: 'Test',
            grade: grade,
            range: range,
            percentage: percent,
            feedback: '',
          ));
      expect(value('4', '1–5'), .75);
      expect(value('0', '0–10'), 0);
      expect(value('—', '0–10'), isNull);
      expect(value('5', '', '72,5 %'), .725);
      expect(value('5', ''), isNull);
      expect(value('4', '4–4'), isNull);
    },
  );
  testWidgets(
    'filter shows assignments across sections and restores materials',
    (tester) async {
      const root = 'https://online-edu.mirea.ru/mod';
      final sections = courseSections([
        for (final i in [1, 2])
          [
            'Topic $i',
            '',
            '',
            [
              ['Work $i', '', '$root/assign/view.php?id=$i'],
              ['File $i', '', '$root/resource/view.php?id=$i'],
            ],
          ],
      ]);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: CampusScaffold(
            body: CourseContents(title: 'Course', sections: sections),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Assignments'));
      await tester.pumpAndSettle();
      expect(find.text('Work 2'), findsOneWidget);
      expect(find.text('File 1'), findsNothing);
      await tester.tap(find.text('Assignments'));
      await tester.pumpAndSettle();
      expect(find.text('File 1'), findsOneWidget);
    },
  );
  testWidgets('sign-in and catalog are available on small screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    bool signed = false, opened = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: CampusScaffold(
          body: MoodleWelcome(
            signIn: () => signed = true,
            catalog: () => opened = true,
          ),
        ),
      ),
    );
    for (final s in ['Sign in with MIREA', 'Catalog']) {
      await tester.ensureVisible(find.text(s));
      await tester.pumpAndSettle();
      await tester.tap(find.text(s));
      await tester.pumpAndSettle();
    }
    expect(signed, isTrue);
    expect(opened, isTrue);
    expect(tester.takeException(), isNull);
  });
}
