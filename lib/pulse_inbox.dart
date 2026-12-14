part of 'pulse_api.dart';

typedef InboxPageData = ({List<InboxItem> items, String next});
typedef FormAnswer = ({String name, String value});

class InboxItem {
  const InboxItem({
    required this.id,
    required this.title,
    this.received,
    this.category = '',
    this.body = '',
    this.unread = false,
    this.number = 0,
    this.status = 0,
  });
  final String id, title, category, body;
  final bool unread;
  final int number, status;
  final DateTime? received;
}

const _notices = '/rtu_tc.notifications.api.NotificationsServerService';
const _mfc = '/rtu.mfc.pulse.api.ApplicationsService';

extension PulseInbox on PulseApi {
  Future<Uint8List> _inboxCall(
    String cookie,
    String method,
    List<int> request,
  ) {
    if (serverAccountId(cookie) != null) throw const FormatException();
    return _call(cookie, method, request);
  }

  Future<InboxPageData> inbox(
    String cookie, {
    String? student,
    String token = '',
  }) async {
    final forms = student != null;
    if (student != null && student.isEmpty) throw const FormatException();
    final data = await _inboxCall(
      cookie,
      forms ? '$_mfc/GetApplications' : '$_notices/GetNotifications',
      [
        if (student != null) ..._field(1, utf8.encode(student)),
        if (token.isNotEmpty)
          ..._field(forms ? 2 : 1, _field(1, utf8.encode(token))),
      ],
    );
    final items = <InboxItem>[];
    for (final row in data.all(1)) {
      final id = row.text(1);
      if (id.isEmpty) continue;
      final seconds = row.one(forms ? 4 : 8).number(1);
      final received = seconds > 0
          ? DateTime.fromMillisecondsSinceEpoch(seconds * 1000)
          : null;
      items.add(
        forms
            ? InboxItem(
                id: id,
                title: row.one(5).text(2),
                number: row.number(2),
                status: row.number(3),
                received: received,
              )
            : InboxItem(
                id: id,
                title: row.text(3),
                body: row.text(4),
                category: row.text(2),
                unread: row.number(7) == 0,
                received: received,
              ),
      );
    }
    return (items: items, next: data.one(2).text(1));
  }

  Future<void> readNotice(
    String cookie,
    String id, {
    bool earlier = false,
  }) async {
    if (id.isEmpty) throw const FormatException();
    await _inboxCall(cookie, '$_notices/ReadNotifications', [
      ..._field(1, utf8.encode(id)),
      if (earlier) 16,
      if (earlier) 1,
    ]);
  }

  Future<List<FormAnswer>> applicationAnswers(String cookie, String id) async {
    if (id.isEmpty) throw const FormatException();
    final data = await _inboxCall(
      cookie,
      '$_mfc/GetOneApplicationInfo',
      _field(1, utf8.encode(id)),
    );
    if (data.one(1).text(1) != id) throw const FormatException();
    final result = <FormAnswer>[];
    for (final row in data.all(2)) {
      final field = row.one(1);
      if (field.number(4) != 0 || field.text(2).isEmpty) continue;
      final labels = {for (final v in field.all(6)) v.text(1): v.text(2)};
      final answers = [
        for (final n in [2, 3])
          for (final v in row.one(n).all(1)) labels[v.text(2)] ?? '',
        for (final n in [4, 5]) row.one(n).one(1).text(2),
        for (final file in row.one(6).all(1)) file.text(3),
      ].where((v) => v.isNotEmpty);
      result.add((
        name: field.text(2),
        value: answers.isEmpty ? '—' : answers.join('\n'),
      ));
    }
    return result;
  }
}

enum DeliveryChannel { email, phone, push, max }

typedef DeliveryOption = ({bool enabled, bool editable});
typedef NoticeCategory = ({
  String id,
  String title,
  String description,
  Map<DeliveryChannel, DeliveryOption> channels,
});

extension PulseDelivery on PulseApi {
  Future<List<NoticeCategory>> noticeCategories(String cookie) async {
    final data = await _inboxCall(
      cookie,
      '$_notices/GetAvailableCategories',
      [],
    );
    return [
      for (final row in data.all(1))
        if (row.text(1).isNotEmpty)
          (
            id: row.text(1),
            title: row.text(2),
            description: row.one(3).text(1),
            channels: {
              for (final c in DeliveryChannel.values)
                if (row.all(4 + c.index).isNotEmpty)
                  c: (
                    enabled: row.one(4 + c.index).number(1) != 0,
                    editable: row.one(4 + c.index).number(2) != 0,
                  ),
            },
          ),
    ];
  }

  Future<void> updateDelivery(
    String cookie,
    Map<(String, DeliveryChannel), bool> changes,
  ) async {
    if (changes.isEmpty) return;
    // Merge against fresh options so a second device's unrelated changes survive.
    final categories = await noticeCategories(cookie);
    for (final key in changes.keys) {
      if (!categories.any(
        (row) => row.id == key.$1 && row.channels[key.$2]?.editable == true,
      )) {
        throw const FormatException();
      }
    }
    final response = await _inboxCall(
      cookie,
      '$_notices/UpdateSubscribedCategories',
      [
        for (final row in categories)
          ..._field(1, [
            ..._field(1, utf8.encode(row.id)),
            for (final channel in row.channels.entries)
              if (changes[(row.id, channel.key)] ?? channel.value.enabled) ...[
                (channel.key.index + 2) << 3,
                1,
              ],
          ]),
      ],
    );
    if (response.number(1) != 1) throw const FormatException();
  }
}
