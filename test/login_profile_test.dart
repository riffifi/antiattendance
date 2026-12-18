import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/login_profile.dart';
import 'package:antiattendance/pulse_login.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'a temporary profile retries disposal after the platform view closes',
    (tester) async {
      final profile = LoginProfile.single();
      expect(profile.profile, matches(RegExp(r'^aa_batch_[0-9]+_[0-9]+$')));
      expect(
        BatchLoginSettings(profile.profile).toMap()['sessionProfile'],
        profile.profile,
      );
      const channel = MethodChannel('antiattendance/batch_login');
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call);
        return calls.length == 2;
      });
      final done = profile.dispose();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1100));
      expect(calls, hasLength(1));
      await tester.pump(const Duration(seconds: 1));
      await done;
      expect(calls, hasLength(2));
      for (final call in calls) {
        expect(call.method, 'dispose');
        expect(call.arguments, {'profile': profile.profile});
      }
    },
  );
  testWidgets(
    'without profile support a student can cancel before browser reset',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(builder: (_) => const PulseLoginPage()),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.textContaining('will clear portal'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Open'), findsOneWidget);
    },
  );
}
