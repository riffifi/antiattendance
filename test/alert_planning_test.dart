import 'package:antiattendance/alert_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 11, 13, 6);
  AppAlertPlan plan({
    AppAlertBaseline previous = const AppAlertBaseline(),
    List<Map<String, dynamic>> incoming = const [],
    List<Map<String, dynamic>> outgoing = const [],
    List<Map<String, dynamic>> grants = const [],
    bool connected = true,
  }) => planAccountAlerts(
    mine: {'requests': incoming},
    shared: {'requests': outgoing, 'passes': grants},
    account: {'connected': connected, 'account': true},
    previous: previous,
    now: now,
  );
  test(
    'request snapshots notify once, and known grants are not new approvals',
    () {
      final first = plan(
        incoming: [
          {'id': 'req-a', 'label': 'Alice'},
        ],
        grants: [
          {'account_id': 'owner-a', 'label': 'Sam'},
        ],
      );
      expect(first.events.map((e) => e.kind), [AppAlertKind.passRequest]);
      expect(
        plan(
          previous: first.baseline,
          incoming: [
            {'id': 'req-a', 'label': 'Alice'},
          ],
          grants: [
            {'account_id': 'owner-a'},
          ],
        ).events,
        isEmpty,
      );
    },
  );
  test('approval, request change and revocation are distinguished without inferring denial', () {
    final previous = AppAlertBaseline(
      outgoing: {'req-a': 'owner-a', 'req-b': 'owner-b'},
      connected: true,
    );
    final result = plan(
      previous: previous,
      grants: [
        {'account_id': 'owner-a', 'label': 'Sam'},
      ],
    );
    expect(
      result.events.map((e) => e.kind),
      containsAll([AppAlertKind.passGranted, AppAlertKind.requestUpdated]),
    );
    expect(
      result.events
          .where((e) => e.kind == AppAlertKind.requestUpdated)
          .single
          .id,
      'request-update:req-b',
    );
    final revoked = plan(previous: result.baseline);
    expect(revoked.events.single.kind, AppAlertKind.passRevoked);
  });
  test('sign-in reminders reset only after the connection recovers', () {
    final first = plan(connected: false);
    expect(first.events.single.kind, AppAlertKind.signIn);
    final repeated = plan(previous: first.baseline, connected: false);
    expect(repeated.events, isEmpty);
    final recovered = plan(previous: repeated.baseline);
    expect(
      plan(previous: recovered.baseline, connected: false).events.single.kind,
      AppAlertKind.signIn,
    );
  });
  test('partial responses cannot overwrite a good baseline', () {
    expect(
      () => planAccountAlerts(
        mine: {'requests': null},
        shared: {'requests': [], 'passes': []},
        account: {'connected': false},
        previous: const AppAlertBaseline(connected: true),
        now: now,
      ),
      throwsFormatException,
    );
    expect(
      () => plan(
        incoming: [
          {'id': ''},
        ],
      ),
      throwsFormatException,
    );
  });
  test('preferences and baseline round-trip with bounded safe defaults', () {
    final prefs = AppAlertPreferences.fromJson({
      'requests': true,
      'classes': false,
      'leadMinutes': 999,
    });
    expect(prefs.leadMinutes, 10);
    expect(prefs.enabled, isTrue);
    expect(AppAlertPreferences.fromJson(prefs.toJson()).requests, isTrue);
    final baseline = const AppAlertBaseline(
      incoming: {'a'},
      outgoing: {'b': 'owner'},
      grants: {'owner'},
      connected: true,
    );
    expect(
      AppAlertBaseline.fromJson(baseline.toJson()).outgoing,
      baseline.outgoing,
    );
  });
  Map<String, dynamic> week({
    String date = '2026-11-13',
    String start = '10:00',
    String end = '11:30',
  }) => {
    'days': [
      {
        'date': date,
        'lessons': [
          {
            'start': start,
            'end': end,
            'subject': 'Algebra',
            'location': 'A-101',
          },
        ],
      },
    ],
  };
  test('class times use Moscow and repeated weeks deduplicate', () {
    final reminders = planClassReminders(
      weeks: [week(), week()],
      now: now,
      leadMinutes: 10,
    );
    expect(reminders, hasLength(1));
    expect(reminders.single.at, DateTime.utc(2026, 11, 13, 6, 50));
    expect(reminders.single.expiresAt, DateTime.utc(2026, 11, 13, 8, 30));
  });
  test(
    'enabling inside the lead window catches upcoming classes, never past ones',
    () {
      final current = DateTime.utc(2026, 11, 13, 6, 55);
      expect(
        planClassReminders(
          weeks: [week()],
          now: current,
          leadMinutes: 10,
        ).single.at,
        current.add(const Duration(seconds: 1)),
      );
      expect(
        planClassReminders(
          weeks: [week()],
          now: DateTime.utc(2026, 11, 13, 7),
          leadMinutes: 10,
        ),
        isEmpty,
      );
    },
  );
  test(
    'invalid calendars and unavailable schedules cannot cancel valid reminders',
    () {
      for (final data in [
        week(date: '2026-02-31'),
        week(start: '25:00'),
        week(end: '09:00'),
        {'days': [], 'schedule_error': 'offline'},
      ]) {
        expect(
          () => planClassReminders(weeks: [data], now: now, leadMinutes: 10),
          throwsFormatException,
        );
      }
    },
  );
}
