import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/lk_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final root = Uri.https('lk.mirea.ru', '/');
  final data = LkData.parse({
    'links': [
      for (final path in [
        'profile',
        'services',
        'education',
        'schedule',
        'profile',
      ])
        [path, 'https://lk.mirea.ru/$path/'],
      ['Help', 'https://student.mirea.ru/help/'],
      ['Online', 'https://online-edu.mirea.ru/login/'],
      ['External', 'https://example.com/education/'],
      ['Session', 'https://lk.mirea.ru/profile/?session=abc'],
      ['Sign out', 'https://lk.mirea.ru/services/logout/'],
    ],
    'records': [
      [
        'Department',
        [
          ['Programme', 'Applied mathematics'],
          ['Group', 'T-123'],
        ],
      ],
    ],
    'form': true,
  }, root);
  test('LK keeps distinct navigation items and omits action or external destinations', () {
    expect(data.links.map((e) => e.label), [
      'profile',
      'services',
      'education',
      'schedule',
      'Help',
      'Online',
    ]);
    for (final address in [
      'http://lk.mirea.ru/profile/',
      'https://lk.mirea.ru.example.com/profile/',
      'https://lk.mirea.ru/services/delete/',
      'https://lk.mirea.ru/services/index.php?x=3',
      'https://lk.mirea.ru/auth/sso.php',
    ]) {
      expect(lkDestination(Uri.parse(address)), isFalse);
    }
    expect(() => LkData.parse(null, root), throwsFormatException);
  });
  testWidgets(
    'native LK search filters records and navigates at enlarged text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      LkItem? selected;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(AppThemeMode.dark),
          home: Scaffold(
            body: LkDashboard(data: data, open: (v) => selected = v),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('cannot be submitted'), findsOneWidget);
      await tester.enterText(find.byType(EditableText).first, 't-123');
      await tester.pumpAndSettle();
      expect(find.text('Department'), findsOneWidget);
      expect(find.text('profile'), findsNothing);
      await tester.enterText(find.byType(EditableText).first, 'EDUC');
      await tester.pumpAndSettle();
      expect(find.text('Department'), findsNothing);
      await tester.tap(find.text('education'));
      await tester.pumpAndSettle();
      expect(selected?.uri.path, '/education/');
      expect(tester.takeException(), isNull);
    },
  );
}
