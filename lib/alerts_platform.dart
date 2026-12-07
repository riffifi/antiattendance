import 'package:flutter/services.dart';

import 'alert_models.dart';
import 'alert_copy.dart';

const appAlertsChannel = MethodChannel('antiattendance/app_alerts');

class AppAlertRecord {
  const AppAlertRecord(this.alert, {required this.read});
  final AppAlertDraft alert;
  final bool read;
}

class AppAlertsState {
  const AppAlertsState({
    required this.revision,
    required this.version,
    required this.scope,
    required this.permission,
    required this.exact,
    required this.preferences,
    required this.baseline,
    required this.inbox,
    required this.tasks,
  });
  final int revision, version;
  final String scope;
  final bool permission, exact;
  final AppAlertPreferences preferences;
  final AppAlertBaseline baseline;
  final List<AppAlertRecord> inbox;
  final List<AppAlertDraft> tasks;
  factory AppAlertsState.fromJson(Map<String, dynamic> data) {
    Map<String, dynamic> object(Object? value) =>
        value is Map ? value.cast<String, dynamic>() : {};
    List<Map<String, dynamic>> rows(Object? value) => value is List
        ? value.whereType<Map>().map((v) => v.cast<String, dynamic>()).toList()
        : [];
    final inbox = <AppAlertRecord>[], tasks = <AppAlertDraft>[];
    for (final row in rows(data['inbox'])) {
      try {
        inbox.add(
          AppAlertRecord(
            AppAlertDraft.fromJson(row),
            read: row['read'] == true,
          ),
        );
      } catch (_) {}
    }
    for (final row in rows(data['tasks'])) {
      try {
        tasks.add(AppAlertDraft.fromJson(row));
      } catch (_) {}
    }
    return AppAlertsState(
      revision: (data['revision'] as num?)?.toInt() ?? 0,
      version: (data['version'] as num?)?.toInt() ?? 0,
      scope: '${data['scope'] ?? ''}',
      permission: data['permission'] == true,
      exact: data['exact'] == true,
      preferences: AppAlertPreferences.fromJson(object(data['options'])),
      baseline: AppAlertBaseline.fromJson(object(data['baseline'])),
      inbox: inbox,
      tasks: tasks,
    );
  }
}

abstract class AppAlertsPlatform {
  Future<AppAlertsState> state(String scope);
  Future<bool> configure(
    String scope,
    AppAlertsState current,
    AppAlertPreferences preferences,
    AppAlertCopy copy,
  );
  Future<bool> commit(
    String scope,
    AppAlertsState current,
    AppAlertPlan plan,
    AppAlertCopy copy, {
    List<AppAlertDraft>? tasks,
  });
  Future<bool> requestPermission();
  Future<void> openSystemSettings({bool exact = false});
  Future<void> markRead(String scope, {String? id});
  Future<void> clearHistory(String scope);
  Future<bool> testNotification(String scope, AppAlertCopy copy);
}

class NativeAppAlertsPlatform implements AppAlertsPlatform {
  const NativeAppAlertsPlatform();
  @override
  Future<AppAlertsState> state(String scope) async => AppAlertsState.fromJson(
    (await appAlertsChannel.invokeMapMethod<String, dynamic>('state', {
          'scope': scope,
        })) ??
        {},
  );
  @override
  Future<bool> configure(
    String scope,
    AppAlertsState current,
    AppAlertPreferences preferences,
    AppAlertCopy copy,
  ) async =>
      await appAlertsChannel.invokeMethod<bool>('configure', {
        'scope': scope,
        'revision': current.revision,
        'version': current.version,
        'options': {...preferences.toJson(), 'copy': copy.channels},
      }) ??
      false;
  @override
  Future<bool> commit(
    String scope,
    AppAlertsState current,
    AppAlertPlan plan,
    AppAlertCopy copy, {
    List<AppAlertDraft>? tasks,
  }) async =>
      await appAlertsChannel.invokeMethod<bool>('commit', {
        'scope': scope,
        'revision': current.revision,
        'version': current.version,
        'generation': current.baseline.generation,
        'baseline': plan.baseline.toJson(),
        'events': plan.events.map(copy.render).toList(),
        if (tasks != null) 'tasks': tasks.map(copy.render).toList(),
      }) ??
      false;
  @override
  Future<bool> requestPermission() async =>
      await const MethodChannel('antiattendance/study_summary')
          .invokeMethod<bool>('requestPermission') ??
      false;
  @override
  Future<void> openSystemSettings({bool exact = false}) =>
      appAlertsChannel.invokeMethod('settings', {'exact': exact});
  @override
  Future<void> markRead(String scope, {String? id}) =>
      appAlertsChannel.invokeMethod('read', {'scope': scope, 'id': id});
  @override
  Future<void> clearHistory(String scope) =>
      appAlertsChannel.invokeMethod('clear', {'scope': scope});
  @override
  Future<bool> testNotification(String scope, AppAlertCopy copy) async =>
      await appAlertsChannel.invokeMethod<bool>('test', {
        'scope': scope,
        'title': copy.text('Notifications are ready', 'Уведомления готовы'),
        'body': copy.text(
          'AA can send notifications on this device.',
          'AA может отправлять уведомления на этом устройстве.',
        ),
      }) ??
      false;
}
