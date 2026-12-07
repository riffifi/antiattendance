import 'package:antiattendance/alert_copy.dart';
import 'package:antiattendance/alert_models.dart';
import 'package:antiattendance/alert_sync.dart';
import 'package:antiattendance/alerts_platform.dart';
import 'package:antiattendance/server_api.dart';
import 'package:antiattendance/server_sessions.dart';
import 'package:flutter_test/flutter_test.dart';

class TestApi extends AaServerApi {
  TestApi() : super(SessionServerClient('https://aa.example'));
  bool accountFails = false, calendarFails = false;
  void Function()? afterAccount;
  @override
  Future<Map<String, dynamic>> account() async {
    afterAccount?.call();
    if (accountFails) throw StateError('offline');
    return {'account': true, 'connected': true};
  }

  @override
  Future<Map<String, dynamic>> myPass() async => {'requests': []};
  @override
  Future<Map<String, dynamic>> passes() async => {'requests': [], 'passes': []};
  @override
  Future<Map<String, dynamic>> schedule({int week = 0, int? group}) async {
    if (calendarFails) throw StateError('offline');
    return {'days': []};
  }
}

class TestPlatform implements AppAlertsPlatform {
  AppAlertPlan? committed;
  List<AppAlertDraft>? tasks;
  int commits = 0;
  bool accept = true;
  @override
  Future<AppAlertsState> state(String scope) async => AppAlertsState(
    revision: 3,
    version: 4,
    scope: scope,
    permission: true,
    exact: true,
    preferences: const AppAlertPreferences(requests: true, classes: true),
    baseline: const AppAlertBaseline(generation: 7, incoming: {'old'}),
    inbox: const [],
    tasks: const [],
  );
  @override
  Future<bool> commit(
    String scope,
    AppAlertsState current,
    AppAlertPlan plan,
    AppAlertCopy copy, {
    List<AppAlertDraft>? tasks,
  }) async {
    commits++;
    committed = plan;
    this.tasks = tasks;
    return accept;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late TestApi api;
  late TestPlatform platform;
  setUp(() {
    api = TestApi();
    platform = TestPlatform();
  });
  tearDown(() => api.client.close());
  AppAlertSync service({bool Function()? isCurrent}) => AppAlertSync(
    api: api,
    platform: platform,
    scope: 'account',
    isCurrent: isCurrent ?? () => true,
    copy: const AppAlertCopy('en'),
  );
  test(
    'failed calendar preserves alarms while account baseline advances',
    () async {
      api.calendarFails = true;
      expect(await service().sync(), false);
      expect(platform.commits, 1);
      expect(platform.tasks, isNull);
      expect(platform.committed!.baseline.generation, 8);
    },
  );
  test('failed account preserves baseline while valid empty calendar cancels alarms', () async {
    api.accountFails = true;
    expect(await service().sync(), false);
    expect(platform.tasks, isEmpty);
    expect(platform.committed!.events, isEmpty);
    expect(platform.committed!.baseline.incoming, {'old'});
  });
  test('fully unavailable data does not commit', () async {
    api.accountFails = api.calendarFails = true;
    expect(await service().sync(), false);
    expect(platform.commits, 0);
  });
  test('sign-out during a fetch prevents commit', () async {
    var current = true;
    api.afterAccount = () => current = false;
    expect(await service(isCurrent: () => current).sync(), false);
    expect(platform.commits, 0);
  });
  test('native rejection is not reported as successful sync', () async {
    platform.accept = false;
    expect(await service().sync(), false);
  });
  test('parallel callers share one account snapshot', () async {
    final sync = service();
    expect(await Future.wait([sync.sync(), sync.sync()]), [true, true]);
    expect(platform.commits, 1);
  });
  test('identity scope includes server and identity provider', () {
    final scope = alertAccountScope('https://a', 'https://id', 'person');
    expect(scope, hasLength(64));
    expect(
      scope,
      isNot(alertAccountScope('https://b', 'https://id', 'person')),
    );
    expect(
      scope,
      isNot(alertAccountScope('https://a', 'https://other', 'person')),
    );
  });
}
