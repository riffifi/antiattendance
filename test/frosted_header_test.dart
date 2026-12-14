import 'package:antiattendance/about_page.dart';
import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/campus_design.dart';
import 'package:antiattendance/frontend/frosted_header.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'content scrolls beneath frosted controls and focus clears the full header',
    (tester) async {
      tester.view.physicalSize = const Size(390, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 760),
              padding: EdgeInsets.only(top: 30),
            ),
            child: CampusScaffold(
              scrollBehind: true,
              appBar: const CampusAppBar(title: Text('Records')),
              body: TopBarScroll(
                builder: (inset) => ListView(
                  padding: inset,
                  children: [
                    for (int i = 1; i <= 26; i++)
                      SizedBox(height: 70, child: Text('Record $i')),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      final bar = find.byType(FrostedHeader);
      expect(
        find.descendant(of: bar, matching: find.byType(BackdropFilter)),
        findsWidgets,
      );
      final bottom = tester.getBottomLeft(bar).dy;
      expect(bottom, 94);
      expect(tester.getTopLeft(find.text('Record 1')).dy, bottom);
      await tester.drag(find.byType(ListView), const Offset(0, -110));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Record 2')).dy, lessThan(bottom));
      expect(tester.getBottomLeft(bar).dy, bottom);
      await tester.ensureVisible(find.text('Record 7'));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('Record 7')).dy,
        greaterThanOrEqualTo(bottom - .1),
      );
    },
  );
  testWidgets('About title, identity and version share one center line', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const AboutPage(version: '4.1.0'),
      ),
    );
    await tester.pumpAndSettle();
    for (final label in ['About', 'AntiAttendance', 'v4.1.0']) {
      expect(tester.getCenter(find.text(label)).dx, closeTo(195, 1));
    }
    expect(find.byType(FrostedHeader), findsOneWidget);
  });
}
