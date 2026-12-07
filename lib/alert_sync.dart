import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';

import 'aa_id.dart';
import 'alert_copy.dart';
import 'alert_models.dart';
import 'alerts_platform.dart';
import 'app_settings.dart';
import 'server_api.dart';
import 'server_sessions.dart';

String alertAccountScope(String server, String provider, String user) => sha256
    .convert(utf8.encode(jsonEncode([server, provider, user])))
    .toString();

/// A failed calendar fetch leaves existing alarms intact. A failed account
/// snapshot never turns missing data into a revoked pass or a new request.
class AppAlertSync {
  AppAlertSync({
    required this.api,
    required this.platform,
    required this.scope,
    required this.isCurrent,
    required this.copy,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;

  final AaServerApi api;
  final AppAlertsPlatform platform;
  final String scope;
  final bool Function() isCurrent;
  final AppAlertCopy copy;
  final DateTime Function() now;
  Future<bool>? _running;

  Future<bool> sync() =>
      _running ??= _sync().whenComplete(() => _running = null);

  Future<bool> _sync() async {
    final current = await platform.state(scope);
    if (!isCurrent() || current.scope != scope) return false;
    if (!current.preferences.enabled) return true;
    AppAlertPlan? accountPlan;
    List<AppAlertDraft>? tasks;
    var complete = true;
    try {
      final account = await api.account();
      final mine = account['account'] == true
          ? await api.myPass()
          : <String, dynamic>{'requests': <Object>[]};
      final shared = account['account'] == true
          ? await api.passes()
          : <String, dynamic>{'requests': <Object>[], 'passes': <Object>[]};
      accountPlan = planAccountAlerts(
        mine: mine,
        shared: shared,
        account: account,
        previous: current.baseline,
        now: now(),
      );
    } catch (_) {
      complete = false;
    }
    if (current.preferences.classes) {
      try {
        final weeks = await Future.wait([
          api.schedule(),
          api.schedule(week: 1),
        ]);
        tasks = planClassReminders(
          weeks: weeks,
          now: now(),
          leadMinutes: current.preferences.leadMinutes,
        );
      } catch (_) {
        complete = false;
      }
    }
    if (!isCurrent()) return false;
    // Calendar-only progress still uses a new baseline generation for the
    // native compare-and-set shared with other foreground/background workers.
    final plan =
        accountPlan ??
        AppAlertPlan(
          events: const [],
          baseline: AppAlertBaseline(
            incoming: current.baseline.incoming,
            outgoing: current.baseline.outgoing,
            grants: current.baseline.grants,
            connected: current.baseline.connected,
            generation: current.baseline.generation + 1,
          ),
        );
    if (accountPlan == null && tasks == null) return false;
    final committed = await platform.commit(
      scope,
      current,
      plan,
      copy,
      tasks: tasks,
    );
    return committed && complete;
  }
}

Future<void> runAppAlertsBackground() async {
  WidgetsFlutterBinding.ensureInitialized();
  var success = false;
  try {
    await AaId.initialize();
    await ServerSessions.initialize();
    final server = ServerSessions.active;
    final session = AaId.session;
    if (server == null || session == null) {
      success = true;
      return;
    }
    final provider = AaId.url;
    final scope = alertAccountScope(
      server.base.origin,
      provider,
      session.userId,
    );
    success = await AppAlertSync(
      api: AaServerApi(server),
      platform: const NativeAppAlertsPlatform(),
      scope: scope,
      isCurrent: () =>
          AaId.session?.userId == session.userId &&
          AaId.url == provider &&
          identical(ServerSessions.active, server),
      copy: AppAlertCopy(await AppSettingsStore().loadLanguage() ?? 'en'),
    ).sync();
  } finally {
    await appAlertsChannel.invokeMethod('finished', {'success': success});
  }
}
