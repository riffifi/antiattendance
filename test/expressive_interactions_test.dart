import 'package:antiattendance/campus_design.dart';
import 'package:antiattendance/expressive.dart';
import 'package:antiattendance/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final sheet in [true, false]) {
    testWidgets(
      'predictive back ${sheet ? 'sheet' : 'dialog'} follows, cancels and commits',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light.copyWith(platform: TargetPlatform.android),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () {
                    if (sheet) {
                      showExpressiveSheet<void>(
                        context: context,
                        builder: (_) =>
                            const SizedBox(height: 240, child: Text('Popup')),
                      );
                    } else {
                      showExpressiveDialog<void>(
                        context: context,
                        builder: (_) =>
                            const AlertDialog(content: Text('Popup')),
                      );
                    }
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(find.text('Popup'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Popup'), findsNothing);
        expect(find.text('Open'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('back closes the pass picker before leaving its screen', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: const Scaffold(body: Text('Home')),
      ),
    );
    navigator.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: AppPassPicker(
            enabled: true,
            hint: 'Your account',
            items: const [
              PassPickerItem(value: 'a', label: 'Alice', selected: true),
              PassPickerItem(value: 'b', label: 'Bob'),
            ],
            onChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(AppPassPicker));
    await tester.pumpAndSettle();
    expect(find.text('Bob'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Bob'), findsNothing);
    expect(find.byType(AppPassPicker), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('expressive menu closes on back and selects actions', (
    tester,
  ) async {
    Object? choice;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light.copyWith(platform: TargetPlatform.android),
        home: Scaffold(
          body: AppActionMenu(
            entries: const [CampusMenuEntry(value: 'rename', label: 'Rename')],
            onSelected: (value) => choice = value,
            anchorBuilder: (_, open) => CampusButton.text(
              onPressed: open,
              child: const Text('Actions'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Actions'));
    await tester.pumpAndSettle();
    expect(find.text('Rename'), findsOneWidget);
    expect(find.text('Rename'), findsOneWidget);
    expect(find.byType(PopupMenuItem<CampusMenuEntry>), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Rename'), findsNothing);
    await tester.tap(find.text('Actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    expect(choice, 'rename');
    expect(find.text('Rename'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
