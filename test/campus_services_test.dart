import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/campus_services_page.dart';
import 'package:antiattendance/schedule_compare_page.dart';
import 'package:antiattendance/server_api.dart';
import 'package:antiattendance/server_sessions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _ScheduleServer extends AaServerApi {
  _ScheduleServer() : super(SessionServerClient('https://aa.example'));

  @override
  Future<Map<String, dynamic>> searchGroups(String query) async => {
    'groups': [
      {'id': query == 'Group A' ? 1 : 2, 'name': query},
    ],
  };

  @override
  Future<Map<String, dynamic>> schedule({int week = 0, int? group}) async {
    final now = DateTime.now().toUtc().add(const Duration(hours: 3));
    final date = DateTime.utc(
      now.year,
      now.month,
      now.day - now.weekday + 1,
    ).add(Duration(days: week * 7)).toIso8601String().substring(0, 10);
    return {
      'group_id': group,
      'monday': date,
      'days': [
        {
          'date': date,
          'lessons': [
            {
              'subject': group == 1 ? 'Discrete mathematics' : 'Physics',
              'start': '09:00',
              'end': '10:30',
              'location': 'A-201',
            },
          ],
        },
      ],
    };
  }
}

void main() {
  testWidgets('Services opens the native academic screen', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: CampusServicesPage()),
      ),
    );
    await tester.tap(find.text('Grades and study plan'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to Pulse'), findsOneWidget);
  });

  testWidgets('Pulse services opens the separate QR sign-in flow', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: CampusServicesPage()),
      ),
    );
    final service = find.text('Approve sign-in by QR');
    await tester.scrollUntilVisible(
      service.hitTestable(),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    expect(service, findsOneWidget);
    await tester.tap(service);
    await tester.pumpAndSettle();
    expect(
      find.text('QR scanning is available on Android and iOS.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('comparison loads both selected groups for the same week', (
    tester,
  ) async {
    final server = _ScheduleServer();
    addTearDown(server.client.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ScheduleComparePage(server: server),
      ),
    );
    Future<void> choose(String slot, String group) async {
      await tester.tap(find.text(slot));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), group);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: find.byType(ListView), matching: find.text(group)),
      );
      await tester.pumpAndSettle();
    }

    await choose('First group', 'Group A');
    await choose('Second group', 'Group B');
    final scroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Discrete mathematics'),
      100,
      scrollable: scroll,
    );
    expect(find.text('Discrete mathematics'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Physics'),
      100,
      scrollable: scroll,
    );
    expect(find.text('Physics'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
