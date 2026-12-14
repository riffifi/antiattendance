import 'package:antiattendance/campus_design.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'completed actions have distinct feedback; cancelled and disabled taps do not',
    (tester) async {
      final feedback = <Object?>[];
      var actions = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            feedback.add(call.arguments);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                CampusButton.filled(
                  onPressed: () => actions++,
                  child: const Text('Primary'),
                ),
                CampusButton.text(
                  onPressed: () => actions++,
                  child: const Text('Secondary'),
                ),
                const CampusButton.text(
                  onPressed: null,
                  child: Text('Disabled'),
                ),
              ],
            ),
          ),
        ),
      );
      final cancelled = await tester.startGesture(
        tester.getCenter(find.text('Primary')),
      );
      await tester.pump();
      expect(actions, 0);
      await cancelled.cancel();
      await tester.pumpAndSettle();
      expect(feedback, isEmpty);
      expect(actions, 0);
      await tester.tap(find.text('Disabled'));
      expect(feedback, isEmpty);
      await tester.tap(find.text('Primary'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Secondary'));
      await tester.pumpAndSettle();
      expect(actions, 2);
      expect(feedback, [
        'HapticFeedbackType.mediumImpact',
        'HapticFeedbackType.selectionClick',
      ]);
    },
  );
}
