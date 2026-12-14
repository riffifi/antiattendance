import 'package:antiattendance/campus_design.dart';
import 'package:antiattendance/frontend/flclashx/icons/glyph_icon.dart';
import 'package:antiattendance/frontend/flclashx/switch.dart';
import 'package:antiattendance/frontend/material_controls.dart';
import 'package:antiattendance/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget shell(Widget child, {bool reduced = false}) => MaterialApp(
    theme: AppTheme.build(AppThemeMode.dark),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
      child: child!,
    ),
    home: Scaffold(
      body: Align(alignment: Alignment.topLeft, child: child),
    ),
  );

  for (final reduced in [false, true]) {
    testWidgets(
      'compact switch stays in place while its label changes; reduced: $reduced',
      (tester) async {
        var value = false;
        await tester.pumpWidget(
          shell(
            StatefulBuilder(
              builder: (context, update) => CampusSwitch(
                label: 'Enabled',

                value: value,

                onChanged: (next) => update(() => value = next),
              ),
            ),
            reduced: reduced,
          ),
        );
        final track = find.byType(CommonSwitch);
        final before = tester.getRect(track);
        await tester.tap(find.byType(CampusSwitch));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 70));
        expect(value, isTrue);
        expect(tester.getRect(track), before);
        await tester.pumpAndSettle();
        expect(tester.getRect(track), before);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'navigation chevrons acknowledge a press without moving the row',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        shell(
          CampusListItem(
            headline: 'Settings',
            navigation: true,
            onTap: () => calls++,
          ),
        ),
      );
      final row = find.byType(CampusListItem);
      final glyph = find.byType(GlyphIcon);
      final original = tester.getCenter(glyph);
      final bounds = tester.getRect(row);
      final press = await tester.startGesture(
        tester.getCenter(find.text('Settings')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.getCenter(glyph).dx, closeTo(original.dx, .01));
      expect(tester.getRect(row), bounds);
      expect(calls, 0);
      await press.up();
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(tester.getCenter(glyph).dx, closeTo(original.dx, .01));
    },
  );

  testWidgets('selecting a segment updates its selected state', (tester) async {
    var value = 0;
    await tester.pumpWidget(
      shell(
        StatefulBuilder(
          builder: (context, update) => AaSegments<int>(
            options: const [0, 1],
            value: value,
            labelFor: (v) => v == 0 ? 'One' : 'Two',
            onChanged: (next) => update(() => value = next),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Two'));
    await tester.pumpAndSettle();
    expect(value, 1);
    expect(
      find.ancestor(
        of: find.text('Two'),
        matching: find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.selected == true,
        ),
      ),
      findsOneWidget,
    );
  });
}
