import 'package:antiattendance/app_settings.dart';
import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/dock_editor.dart';
import 'package:antiattendance/dock_items.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('reorder, add Grades, save and restore dock', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final settings = AppSettingsStore();
    tester.view.physicalSize = const Size(340, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => DockEditor(store: settings),
                ),
              ),
              child: const Text('Edit'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byIcon(Icons.drag_handle_rounded).first,
      const Offset(0, 110),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Grades'));
    await tester.tap(find.text('Grades'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final saved = await AppSettingsStore().loadDock();
    expect(saved.first, 1);
    expect(saved.last, 4);
    expect(saved.length, 5);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Reset'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await settings.loadDock(), defaultDock);
  });
}
