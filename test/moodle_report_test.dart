import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/campus_design.dart';
import 'package:material_ui/material_ui.dart';
import 'package:antiattendance/moodle_report.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'native gradebook preserves grade, range, feedback and zero on narrow screens',
    (tester) async {
      const rows =
          '<tr><th>Topic</th></tr><tr><th class="column-itemname">Quiz <span hidden>hidden</span> 1</th><td class="column-grade">0</td><td class="column-range">0–40</td><td class="column-percentage">0%</td><td class="column-feedback">Review &amp; discuss</td></tr>';
      final marks = moodleMarks(rows);
      expect(marks.single.name, 'Quiz 1');
      expect(marks.single.feedback, 'Review & discuss');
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
            appBar: const CampusAppBar(title: Text('Moodle')),
            body: MoodleGradebook(
              marks: marks,
              percent: 75.5,
              title: 'Mathematics',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('75.5%'), findsOneWidget);
      expect(find.text('0'), findsOneWidget);
      expect(find.text('0–40 · 0%'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  test('only canonical Moodle course links can open user reports', () {
    expect(
      reportUri('https://online-edu.mirea.ru/course/view.php?id=312&userid=45')
          .toString(),
      'https://online-edu.mirea.ru/grade/report/user/index.php?id=312',
    );
    for (final link in [
      'http://online-edu.mirea.ru/course/view.php?id=312',
      'https://online-edu.mirea.ru.example.org/course/view.php?id=1',
      'https://online-edu.mirea.ru/course/view.php?id=abc',
    ]) {
      expect(reportUri(link), isNull);
    }
  });
  test('Moodle grade uses only the named item, preserving zero and decimal commas', () {
    String row(String grade) =>
        '<tr><th class="column-itemname"><span>Процент&nbsp;Выполнения ТК</span></th><td class="column-grade">$grade</td></tr>';
    expect(controlPercent(row('75,30 %')), 75.3);
    final shortLabel = row('62,75')
        .replaceFirst('Процент', 'ЗАПОЛНЯЕМЫЙ ВРУЧНУЮ ЭЛЕМЕНТ %');
    expect(controlPercent(shortLabel), 62.75);
    expect(controlPercent(shortLabel.replaceFirst('ТК', 'СК')), isNull);
    expect(controlPercent(row('0')), 0);
    expect(controlPercent(row('—')), isNull);
    expect(controlPercent(row('110')), isNull);
    expect(controlPercent(row('88').replaceFirst('ТК', 'СК')), isNull);
    expect(
      controlPercent(
        row('42.5%').replaceFirst('column-grade', 'column-percentage'),
      ),
      42.5,
    );
  });
}
