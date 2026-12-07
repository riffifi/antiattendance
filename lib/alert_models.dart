/// Semantic alerts contain no credentials and are localized at display time.
enum AppAlertKind {
  passRequest,
  passGranted,
  passRevoked,
  requestUpdated,
  classReminder,
  signIn,
}

class AppAlertPreferences {
  const AppAlertPreferences({
    this.requests = false,
    this.classes = false,
    this.signIn = false,
    this.leadMinutes = 10,
  });
  final bool requests, classes, signIn;
  final int leadMinutes;
  bool get enabled => requests || classes || signIn;
  Map<String, Object> toJson() => {
    'requests': requests,
    'classes': classes,
    'signIn': signIn,
    'leadMinutes': leadMinutes,
  };
  factory AppAlertPreferences.fromJson(Map<String, dynamic> value) =>
      AppAlertPreferences(
        requests: value['requests'] == true,
        classes: value['classes'] == true,
        signIn: value['signIn'] == true,
        leadMinutes:
            value['leadMinutes'] is int &&
                const [5, 10, 15, 30].contains(value['leadMinutes'])
            ? value['leadMinutes'] as int
            : 10,
      );
  AppAlertPreferences copyWith({
    bool? requests,
    bool? classes,
    bool? signIn,
    int? leadMinutes,
  }) => AppAlertPreferences(
    requests: requests ?? this.requests,
    classes: classes ?? this.classes,
    signIn: signIn ?? this.signIn,
    leadMinutes: leadMinutes ?? this.leadMinutes,
  );
}

class AppAlertDraft {
  const AppAlertDraft({
    required this.id,
    required this.kind,
    required this.at,
    required this.details,
    this.expiresAt,
  });
  factory AppAlertDraft.fromJson(Map<String, dynamic> value) {
    final kind = AppAlertKind.values
        .where((k) => k.name == value['kind'])
        .firstOrNull;
    if (kind == null ||
        value['id'] is! String ||
        value['at'] is! int ||
        value['details'] is! Map) {
      throw const FormatException('Invalid saved notification');
    }
    final at = DateTime.fromMillisecondsSinceEpoch(
      value['at'] as int,
      isUtc: true,
    );
    return AppAlertDraft(
      id: value['id'] as String,
      kind: kind,
      at: at,
      expiresAt: value['expiresAt'] is int
          ? DateTime.fromMillisecondsSinceEpoch(
              value['expiresAt'] as int,
              isUtc: true,
            )
          : null,
      details: {
        for (final entry in (value['details'] as Map).entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String,
      },
    );
  }
  String get destination => switch (kind) {
    AppAlertKind.passRequest => 'requests',
    AppAlertKind.passGranted ||
    AppAlertKind.passRevoked ||
    AppAlertKind.requestUpdated => 'passes',
    AppAlertKind.classReminder => 'schedule',
    AppAlertKind.signIn => 'signIn',
  };
  final String id;
  final AppAlertKind kind;
  final DateTime at;
  final DateTime? expiresAt;
  final Map<String, String> details;
  Map<String, Object> toJson() => {
    'id': id,
    'kind': kind.name,
    'at': at.millisecondsSinceEpoch,
    if (expiresAt != null) 'expiresAt': expiresAt!.millisecondsSinceEpoch,
    'details': details,
  };
}

/// Baselines distinguish new requests from repeated background snapshots.
class AppAlertBaseline {
  const AppAlertBaseline({
    this.incoming = const {},
    this.outgoing = const {},
    this.grants = const {},
    this.connected,
    this.generation = 0,
  });
  final Set<String> incoming, grants;
  final Map<String, String> outgoing;
  final bool? connected;
  final int generation;
  Map<String, Object?> toJson() => {
    'incoming': incoming.toList(),
    'outgoing': outgoing,
    'grants': grants.toList(),
    'connected': connected,
    'generation': generation,
  };
  factory AppAlertBaseline.fromJson(Map<String, dynamic> value) {
    Set<String> ids(Object? rows) =>
        rows is List ? rows.whereType<String>().take(200).toSet() : {};
    return AppAlertBaseline(
      incoming: ids(value['incoming']),
      outgoing: value['outgoing'] is Map
          ? {
              for (final e in (value['outgoing'] as Map).entries.take(200))
                if (e.key is String && e.value is String)
                  e.key as String: e.value as String,
            }
          : {},
      grants: ids(value['grants']),
      connected: value['connected'] is bool ? value['connected'] as bool : null,
      generation: value['generation'] is int && value['generation'] >= 0
          ? value['generation'] as int
          : 0,
    );
  }
}

class AppAlertPlan {
  const AppAlertPlan({required this.events, required this.baseline});
  final List<AppAlertDraft> events;
  final AppAlertBaseline baseline;
}

List<Map<String, dynamic>> _rows(Object? value) {
  if (value is! List || value.any((row) => row is! Map)) {
    throw const FormatException('Invalid notification rows');
  }
  return value.map((row) => (row as Map).cast<String, dynamic>()).toList();
}

String _label(Map<String, dynamic> row) =>
    '${row['label'] ?? row['username'] ?? ''}'.trim();
String? _id(Object? value) =>
    value is String && RegExp(r'^[a-zA-Z0-9_-]{1,100}$').hasMatch(value)
    ? value
    : null;

/// Only explicit server state creates an alert. A disappeared request does not
/// imply denial: another client or the owner may have changed it.
AppAlertPlan planAccountAlerts({
  required Map<String, dynamic> mine,
  required Map<String, dynamic> shared,
  required Map<String, dynamic> account,
  required AppAlertBaseline previous,
  required DateTime now,
}) {
  if (mine['requests'] is! List ||
      shared['requests'] is! List ||
      shared['passes'] is! List ||
      account['connected'] is! bool ||
      account['account'] is! bool) {
    throw const FormatException('Incomplete notification snapshot');
  }
  final incoming = <String>{}, grants = <String>{};
  final outgoing = <String, String>{};
  final events = <AppAlertDraft>[];
  for (final row in _rows(mine['requests'])) {
    final id = _id(row['id']);
    if (id == null) {
      throw const FormatException('Invalid notification identifier');
    }
    incoming.add(id);
    if (!previous.incoming.contains(id)) {
      events.add(
        AppAlertDraft(
          id: 'request:$id',
          kind: AppAlertKind.passRequest,
          at: now,
          details: {'name': _label(row)},
        ),
      );
    }
  }
  for (final row in _rows(shared['requests'])) {
    final id = _id(row['id']);
    if (id == null) {
      throw const FormatException('Invalid notification identifier');
    }
    outgoing[id] = _id(row['account_id']) ?? '';
  }
  for (final row in _rows(shared['passes'])) {
    final id = _id(row['account_id']);
    if (id == null) {
      throw const FormatException('Invalid notification identifier');
    }
    grants.add(id);
    if (!previous.grants.contains(id)) {
      events.add(
        AppAlertDraft(
          id: 'grant:$id:${previous.generation + 1}',
          kind: AppAlertKind.passGranted,
          at: now,
          details: {'name': _label(row)},
        ),
      );
    }
  }
  for (final id in previous.grants.difference(grants)) {
    events.add(
      AppAlertDraft(
        id: 'revoked:$id:${previous.generation + 1}',
        kind: AppAlertKind.passRevoked,
        at: now,
        details: const {},
      ),
    );
  }
  for (final entry in previous.outgoing.entries) {
    if (!outgoing.containsKey(entry.key) && !grants.contains(entry.value)) {
      events.add(
        AppAlertDraft(
          id: 'request-update:${entry.key}',
          kind: AppAlertKind.requestUpdated,
          at: now,
          details: const {},
        ),
      );
    }
  }
  // Existing grants on the very first check are inventory, not new approvals.
  if (previous.connected == null) {
    events.removeWhere((e) => e.kind == AppAlertKind.passGranted);
  }
  final connected = account['connected'] as bool;
  if (!connected &&
      (account['account'] == true || previous.connected == true) &&
      previous.connected != false) {
    events.add(
      AppAlertDraft(
        id: 'signin:${previous.generation + 1}',
        kind: AppAlertKind.signIn,
        at: now,
        details: const {},
      ),
    );
  }
  return AppAlertPlan(
    events: events,
    baseline: AppAlertBaseline(
      incoming: incoming,
      outgoing: outgoing,
      grants: grants,
      connected: connected,
      generation: previous.generation + 1,
    ),
  );
}

/// Timetable dates and times are Moscow civil values, never device-local times.
DateTime _classInstant(String date, String time) {
  final d = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(date);
  final t = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(time);
  if (d == null || t == null) throw const FormatException('Invalid class date');
  final year = int.parse(d[1]!),
      month = int.parse(d[2]!),
      day = int.parse(d[3]!);
  final hour = int.parse(t[1]!), minute = int.parse(t[2]!);
  final civil = DateTime.utc(year, month, day, hour, minute);
  if (civil.year != year ||
      civil.month != month ||
      civil.day != day ||
      hour > 23 ||
      minute > 59) {
    throw const FormatException('Invalid class date');
  }
  return civil.subtract(const Duration(hours: 3));
}

List<AppAlertDraft> planClassReminders({
  required Iterable<Map<String, dynamic>> weeks,
  required DateTime now,
  required int leadMinutes,
}) {
  if (!const [5, 10, 15, 30].contains(leadMinutes)) {
    throw ArgumentError.value(leadMinutes);
  }
  final result = <String, AppAlertDraft>{};
  for (final week in weeks) {
    if (week['days'] is! List || week['schedule_error'] != null) {
      throw const FormatException('Schedule unavailable');
    }
    for (final day in _rows(week['days'])) {
      if (day['date'] is! String || day['lessons'] is! List) {
        throw const FormatException('Invalid schedule day');
      }
      for (final lesson in _rows(day['lessons'])) {
        final start = _classInstant(
          day['date'] as String,
          '${lesson['start']}',
        );
        final end = _classInstant(day['date'] as String, '${lesson['end']}');
        if (!end.isAfter(start)) {
          throw const FormatException('Invalid class interval');
        }
        // A newly enabled reminder can still cover an upcoming class inside its lead window. Never replay classes already in progress.
        var at = start.subtract(Duration(minutes: leadMinutes));
        if (!start.isAfter(now) ||
            start.difference(now) > const Duration(days: 8)) {
          continue;
        }
        if (at.isBefore(now)) at = now.add(const Duration(seconds: 1));
        final id = 'class:${start.millisecondsSinceEpoch}';
        result[id] = AppAlertDraft(
          id: id,
          kind: AppAlertKind.classReminder,
          at: at,
          expiresAt: end,
          details: {
            'subject': '${lesson['subject'] ?? ''}',
            'room': '${lesson['location'] ?? ''}',
            'start': start.millisecondsSinceEpoch.toString(),
            'end': end.millisecondsSinceEpoch.toString(),
          },
        );
      }
    }
  }
  return (result.values.toList()..sort((a, b) => a.at.compareTo(b.at)))
      .take(40)
      .toList();
}
