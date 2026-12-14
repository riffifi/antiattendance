import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'campus_design.dart';
import 'frontend/dashboard_card.dart';
import 'l10n.dart';
import 'pulse_api.dart';
import 'pulse_delivery_page.dart';
import 'server_sessions.dart';
import 'student_access.dart';

class ScheduleChangesPage extends StatefulWidget {
  const ScheduleChangesPage({
    super.key,
    required this.server,
    required this.session,
    required this.onSession,
  });
  final SessionServerClient? server;
  final String? session;
  final ValueChanged<String?> onSession;
  @override
  State<ScheduleChangesPage> createState() => _ScheduleChangesPageState();
}

class _ScheduleChangesPageState extends State<ScheduleChangesPage> {
  late final api = PulseApi(server: widget.server);
  late final access = StudentAccess(
    linked: widget.server != null,
    session: widget.session,
    onSession: widget.onSession,
  );
  final query = TextEditingController();
  List<WatchedSchedule> followed = [], results = [];
  bool busy = false, failed = false, searching = false, searchFailed = false;
  Timer? timer;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    if (access.cookie != null) load();
  }

  @override
  void dispose() {
    timer?.cancel();
    query.dispose();
    api.close();
    super.dispose();
  }

  Future<void> load({ScheduleKey? change, bool add = false}) async {
    final cookie = access.cookie;
    if (cookie == null || busy) return;
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      final items = change == null
          ? await api.subscriptions(cookie)
          : await api.watch(cookie, change, add);
      if (!mounted) return;
      followed = [
        ...items.where((s) => s.changed),
        ...items.where((s) => !s.changed),
      ];
      if (add) {
        FocusScope.of(context).unfocus();
        query.clear();
        search('');
      }
    } catch (e) {
      if (mounted) failed = !access.handle(e);
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  void search(String text) {
    timer?.cancel();
    final ticket = ++generation;
    setState(() {
      results = [];
      searchFailed = false;
      searching = text.trim().length >= 2;
    });
    if (!searching) return;
    timer = Timer(const Duration(milliseconds: 350), () async {
      try {
        final matches = await api.findSchedules(text);
        if (mounted && ticket == generation) results = matches;
      } catch (_) {
        if (mounted && ticket == generation) searchFailed = true;
      } finally {
        if (mounted && ticket == generation) {
          setState(() {
            searching = false;
          });
        }
      }
    });
  }

  Future<void> remove(WatchedSchedule row) async {
    final label = tr(context, 'Отписаться', 'Unsubscribe');
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
        content: Text(row.title),
        actions: [
          CampusButton.text(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr(context, 'Отмена', 'Cancel')),
          ),
          CampusButton.filled(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(label),
          ),
        ],
      ),
    );
    if (mounted && accepted == true) await load(change: row.key);
  }

  Future<void> review(WatchedSchedule row) async {
    final previous = access.cookie;
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _Review(api: api, access: access, row: row),
      ),
    );
    if (mounted &&
        (changed == true || access.needsAction || access.cookie != previous)) {
      if (access.needsAction) {
        setState(() {});
      } else {
        await load();
      }
    }
  }

  Widget tile(WatchedSchedule row, {bool result = false}) {
    final exists = followed.any((s) => s.key == row.key);
    final kind = switch (row.key.type) {
      1 => tr(context, 'Группа', 'Group'),
      2 => tr(context, 'Преподаватель', 'Teacher'),
      _ => tr(context, 'Аудитория', 'Room'),
    };
    final scheme = Theme.of(context).colorScheme;
    return CampusListItem(
      headline: row.title,
      supportingText: row.changed
          ? '$kind · ${tr(context, "Есть изменения", "Changes available")}'
          : kind,
      leading: Icon(
        row.changed
            ? Icons.notifications_active_rounded
            : switch (row.key.type) {
                1 => Icons.groups_outlined,
                2 => Icons.person_outline,
                _ => Icons.meeting_room_outlined,
              },
        color: row.changed ? scheme.primary : scheme.onSurfaceVariant,
      ),
      onTap: busy
          ? null
          : result && !exists
          ? () => load(change: row.key, add: true)
          : () => review(row),
      trailing: result && exists
          ? Icon(Icons.check_rounded, color: scheme.primary)
          : IconButton(
              tooltip: result
                  ? tr(context, 'Подписаться', 'Subscribe')
                  : tr(context, 'Отписаться', 'Unsubscribe'),
              icon: Icon(
                result
                    ? Icons.add_circle_outline
                    : Icons.notifications_off_outlined,
              ),
              onPressed: busy
                  ? null
                  : () =>
                        result ? load(change: row.key, add: true) : remove(row),
            ),
      showDivider: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final searchingNow = query.text.trim().length >= 2;
    return CampusScaffold(
      scrollBehind: true,
      appBar: CampusAppBar(
        title: Text(tr(context, 'Изменения расписания', 'Schedule changes')),
        actions: [
          IconButton(
            tooltip: tr(context, 'Обновить', 'Refresh'),
            icon: const Icon(Icons.refresh_rounded),
            onPressed: busy || access.needsAction ? null : () => load(),
          ),
        ],
      ),
      body: TopBarScroll(
        builder: (inset) => ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: inset + const EdgeInsets.fromLTRB(16, 4, 16, 36),
          children: [
            if (busy) const StudentServiceProgress(),
            if (!busy && (failed || access.needsAction))
              StudentAccessCard(access: access, reload: () => load())
            else if (!access.needsAction) ...[
              CampusTextField(
                controller: query,
                label: tr(
                  context,
                  'Группа, преподаватель или аудитория',
                  'Group, teacher or room',
                ),
                leading: const Icon(Icons.search_rounded),
                onChanged: search,
                enabled: !busy,
                trailing: query.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: MaterialLocalizations.of(context)
                            .deleteButtonTooltip,
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          query.clear();
                          search('');
                        },
                      ),
              ),
              const SizedBox(height: 16),
              if (searching)
                const LinearProgressIndicator()
              else if (searchFailed)
                CampusButton.text(
                  onPressed: () => search(query.text),
                  child: Text(tr(context, 'Повторить', 'Retry')),
                )
              else if (searchingNow && results.isEmpty)
                Text(tr(context, 'Ничего не найдено', 'Nothing found'))
              else if (!searchingNow && followed.isEmpty && !busy)
                DashboardCard(
                  child: Text(
                    tr(
                      context,
                      'Найдите расписание и нажмите «+», чтобы следить за изменениями в Пульсе.',
                      'Find a schedule and tap + to follow changes in Pulse.',
                    ),
                  ),
                )
              else
                for (final row in searchingNow ? results : followed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: DashboardCard(
                      padding: EdgeInsets.zero,
                      child: tile(row, result: searchingNow),
                    ),
                  ),
              if (!searchingNow && !busy)
                CampusButton.text(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) =>
                          PulseDeliveryPage(api: api, cookie: access.cookie!),
                    ),
                  ),
                  child: Text(
                    tr(context, 'Каналы уведомлений', 'Delivery channels'),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Review extends StatefulWidget {
  const _Review({required this.api, required this.access, required this.row});
  final PulseApi api;
  final StudentAccess access;
  final WatchedSchedule row;
  @override
  State<_Review> createState() => _ReviewState();
}

class _ReviewState extends State<_Review> {
  ScheduleRevision? revision;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool accept = false}) async {
    if (busy) return;
    final cookie = widget.access.cookie;
    if (cookie == null) return;
    setState(() {
      busy = true;
    });
    try {
      if (accept) {
        await widget.api.acknowledge(
          cookie,
          widget.row.key,
          revision!.snapshot,
        );
        if (mounted) Navigator.pop(context, true);
      } else {
        revision = await widget.api.revision(cookie, widget.row.key);
      }
    } catch (e) {
      if (mounted) {
        widget.access.handle(e);
        revision = null;
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  String when(ScheduleChange c) {
    final l = MaterialLocalizations.of(context);
    String time(DateTime t) => l.formatTimeOfDay(
      TimeOfDay.fromDateTime(t),
      alwaysUse24HourFormat: true,
    );
    final days = [
      '',
      tr(context, 'Понедельник', 'Monday'),
      tr(context, 'Вторник', 'Tuesday'),
      tr(context, 'Среда', 'Wednesday'),
      tr(context, 'Четверг', 'Thursday'),
      tr(context, 'Пятница', 'Friday'),
      tr(context, 'Суббота', 'Saturday'),
      tr(context, 'Воскресенье', 'Sunday'),
    ];
    return [
      if (c.start case final start?)
        '${l.formatMediumDate(start)} · ${time(start)}${c.end == null ? '' : '–${time(c.end!)}'}',
      if (c.day > 0 && c.day < 8) days[c.day],
      if (c.slot > 0) '№ ${c.slot}',
      if (c.parity == 1) tr(context, 'Чётная неделя', 'Even week'),
      if (c.parity == 2) tr(context, 'Нечётная неделя', 'Odd week'),
      if (c.parity == 3) tr(context, 'Каждую неделю', 'Weekly'),
    ].join(' · ');
  }

  Widget change(ScheduleChange c) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context).textTheme;
    Widget version(String label, String text, Color color) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            color == scheme.primary
                ? Icons.add_circle_outline
                : Icons.remove_circle_outline,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.labelLarge?.copyWith(color: color)),
                Text(text, style: theme.bodyLarge),
              ],
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DashboardCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(when(c), style: theme.titleMedium),
            if (c.before.isNotEmpty)
              version(
                c.after.isEmpty
                    ? tr(context, 'Удалено', 'Removed')
                    : tr(context, 'Было', 'Before'),
                c.before,
                scheme.onSurfaceVariant,
              ),
            if (c.after.isNotEmpty)
              version(
                c.before.isEmpty
                    ? tr(context, 'Добавлено', 'Added')
                    : tr(context, 'Стало', 'After'),
                c.after,
                scheme.primary,
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = revision;
    return CampusScaffold(
      scrollBehind: true,
      appBar: CampusAppBar(title: Text(widget.row.title)),
      body: TopBarScroll(
        builder: (inset) => ListView(
          padding: inset + const EdgeInsets.fromLTRB(16, 4, 16, 36),
          children: [
            if (busy)
              const StudentServiceProgress()
            else if (data == null)
              StudentAccessCard(access: widget.access, reload: () => load())
            else ...[
              if (data.changes.isEmpty)
                DashboardCard(
                  child: Text(tr(context, 'Нет изменений', 'No changes')),
                ),
              for (final c in data.changes) change(c),
              if (data.snapshot.isNotEmpty)
                CampusButton.filled(
                  onPressed: () => load(accept: true),
                  child: Text(
                    tr(context, 'Отметить просмотренным', 'Mark as reviewed'),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
