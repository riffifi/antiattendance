import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/frontend/flclashx/sidebar.dart';
import 'package:antiattendance/screen_navigation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'six consecutive taps on the selected Attendance item launch Developer',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var opens = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: ScreenNavigation(
            selectedIndex: 0,
            order: const [3, 4, 0, 8, 2],
            onOpenSettings: () {},
            onSelected: (_) {},
            onDeveloper: () => opens++,
            child: const SizedBox.expand(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (var i = 1; i <= 6; i++) {
        await tester.tap(find.text('Attendance').last);
        await tester.pump(const Duration(milliseconds: 120));
        expect(opens, i == 6 ? 1 : 0);
      }
    },
  );
  testWidgets('phone dock and tablet rail retain an unfinished form', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: StatefulBuilder(
          builder: (context, update) => ScreenNavigation(
            selectedIndex: selected,
            onSelected: (i) => update(() => selected = i),
            child: const TextField(
              decoration: InputDecoration(labelText: 'Draft'),
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Keep this draft');
    final state = tester.state(find.byType(TextField));
    await tester.tap(find.text('Schedule'));
    await tester.pumpAndSettle();
    expect(selected, 1);
    expect(tester.state(find.byType(TextField)), same(state));
    tester.view.physicalSize = const Size(1200, 900);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationSidebar), findsOneWidget);
    expect(tester.state(find.byType(TextField)), same(state));
    expect(find.text('Keep this draft'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'diagnostics require five distinct header pulls and ignore content drags',
    (tester) async {
      var reveals = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: ScreenNavigation(
            selectedIndex: 0,
            onSelected: (_) {},
            onRevealDebug: () => reveals++,
            child: const ColoredBox(
              key: ValueKey('content'),
              color: Colors.white,
              child: SizedBox.expand(),
            ),
          ),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await tester.drag(
          find.byKey(const ValueKey('content')),
          const Offset(0, 120),
        );
      }
      expect(reveals, 0);
      final header = find.byKey(const ValueKey('app-diagnostics-gesture'));
      for (var i = 0; i < 4; i++) {
        await tester.drag(header, const Offset(0, 120));
        await tester.pumpAndSettle();
        expect(reveals, 0);
      }
      await tester.drag(header, const Offset(0, 120));
      await tester.pumpAndSettle();
      expect(reveals, 1);
    },
  );
}
