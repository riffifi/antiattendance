part of 'pulse_api.dart';

typedef ScheduleKey = ({int type, int id});
typedef WatchedSchedule = ({ScheduleKey key, String title, bool changed});
typedef ScheduleRevision = ({String snapshot, List<ScheduleChange> changes});
typedef ScheduleChange = ({
  int day,
  int slot,
  int parity,
  DateTime? start,
  DateTime? end,
  String before,
  String after,
});
const _personal = '/rtu.schedule.api.PersonalScheduleService';

ScheduleKey _scheduleKey(int type, int id) {
  if (type < 1 || type > 3 || id <= 0 || id > 0x7fffffff) {
    throw const FormatException();
  }
  return (type: type, id: id);
}

List<int> _scheduleRef(ScheduleKey key) {
  _scheduleKey(key.type, key.id);
  return _field(1, [8, key.type, 16, ..._varint(key.id)]);
}

String _clockMinutes(int value) =>
    '${(value ~/ 60).toString().padLeft(2, '0')}:${(value % 60).toString().padLeft(2, '0')}';
String _lessonVersion(Uint8List data, bool event) {
  if (data.isEmpty) return '';
  final offset = event ? 2 : 0;
  final details = data.one(6);
  String weeks(int n) {
    if (event) return '';
    final values = <int>[];
    for (final packed in details.all(n)) {
      int index = 0;
      while (index < packed.length) {
        final (value, next) = _readVarint(packed, index);
        values.add(value);
        index = next;
      }
    }
    return values.isEmpty ? '' : '${n == 1 ? '+' : '−'} № ${values.join(', ')}';
  }

  final result = [
    data.text(1 + offset),
    [
      event ? data.text(4) : data.one(2).text(1),
      data.one(event ? 8 : 9).text(1),
    ].where((s) => s.isNotEmpty).join(' · '),
    if (!event && data.number(8) > 0)
      '${_clockMinutes(data.number(7))}–${_clockMinutes(data.number(8))}',
    for (int i = 3; i <= 5; i++)
      data.all(i + offset).map((v) => utf8.decode(v)).join(', '),
    weeks(1),
    weeks(2),
  ].where((s) => s.isNotEmpty).join('\n');
  if (result.isEmpty) throw const FormatException();
  return result;
}

extension ScheduleChanges on PulseApi {
  Future<List<WatchedSchedule>> findSchedules(String query) async {
    final match = query.trim();
    if (match.length < 2) return [];
    final response = await _client
        .get(
          Uri.https(pulseHost, '/schedule/api/search', {
            'match': match,
            'limit': '30',
          }),
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) throw const FormatException();
    final rows = jsonDecode(utf8.decode(response.bodyBytes))['data'] as List;
    return [
      for (final row in rows)
        if (row['scheduleTarget'] case int type when type >= 1 && type <= 3)
          (
            key: _scheduleKey(type, row['id'] as int),
            title: (row['fullTitle'] as String?)?.trim().isNotEmpty == true
                ? row['fullTitle'] as String
                : row['targetTitle'] as String,
            changed: false,
          ),
    ];
  }

  Future<List<WatchedSchedule>> subscriptions(String cookie) async {
    final data = await _inboxCall(
      cookie,
      '$_personal/GetSubscribedSchedules',
      [],
    );
    return [
      for (final row in data.all(1))
        (
          key: _scheduleKey(row.one(1).number(1), row.one(1).number(2)),
          title: row.text(2).isEmpty ? row.text(3) : row.text(2),
          changed: row.number(4) == 1,
        ),
    ];
  }

  Future<List<WatchedSchedule>> watch(
    String cookie,
    ScheduleKey key,
    bool enabled,
  ) async {
    // Pulse replaces the complete list. Merge with the latest server copy.
    final latest = await subscriptions(cookie);
    final keys = latest.map((s) => s.key).toSet();
    if (!(enabled ? keys.add(key) : keys.remove(key))) return latest;
    final result = await _inboxCall(
      cookie,
      '$_personal/UpdateSubscribedSchedules',
      [for (final k in keys) ..._scheduleRef(k)],
    );
    if (result.number(1) != 1) throw const FormatException();
    final confirmed = await subscriptions(cookie);
    if (confirmed.any((s) => s.key == key) != enabled) {
      throw const FormatException();
    }
    return confirmed;
  }

  Future<ScheduleRevision> revision(String cookie, ScheduleKey key) async {
    final data = await _inboxCall(
      cookie,
      '$_personal/GetPersonalScheduleUpdates',
      _scheduleRef(key),
    );
    if (data.all(2).isNotEmpty) {
      return (snapshot: '', changes: <ScheduleChange>[]);
    }
    final revision = data.one(1);
    if (revision.text(3).isEmpty) throw const FormatException();
    final changes = <ScheduleChange>[];
    for (final event in [false, true]) {
      for (final row in revision.all(event ? 2 : 1)) {
        final slot = row.one(1);
        DateTime? time(int field) {
          if (!event) return null;
          final seconds = slot.one(field).number(1);
          // Use Moscow civil time regardless of device zone.
          return seconds == 0
              ? null
              : DateTime.fromMillisecondsSinceEpoch(
                  seconds * 1000,
                  isUtc: true,
                ).add(const Duration(hours: 3));
        }

        for (final cell in row.all(2)) {
          if (cell.one(1).isEmpty && cell.one(2).isEmpty) {
            throw const FormatException();
          }
          changes.add((
            day: event ? 0 : slot.number(1),
            slot: event ? 0 : slot.number(2),
            parity: event ? 0 : slot.number(3),
            start: time(1),
            end: time(2),
            before: _lessonVersion(cell.one(1), event),
            after: _lessonVersion(cell.one(2), event),
          ));
        }
      }
    }
    return (snapshot: revision.text(3), changes: changes);
  }

  Future<void> acknowledge(
    String cookie,
    ScheduleKey key,
    String snapshot,
  ) async {
    if (snapshot.isEmpty) throw const FormatException();
    final result = await _inboxCall(
      cookie,
      '$_personal/AcceptScheduleUpdates',
      [..._scheduleRef(key), ..._field(2, utf8.encode(snapshot))],
    );
    if (result.number(1) != 1) throw const FormatException();
  }
}
