import 'pulse_delivery_page.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'student_access.dart';
import 'campus_design.dart';
import 'frontend/dashboard_card.dart';
import 'frontend/material_controls.dart';
import 'l10n.dart';
import 'pulse_api.dart';

import 'server_sessions.dart';

class PulseInboxPage extends StatefulWidget {
  const PulseInboxPage({
    super.key,
    required this.forms,
    required this.session,
    required this.server,
    required this.onSession,
  });
  final bool forms;
  final String? session;
  final SessionServerClient? server;
  final ValueChanged<String?> onSession;
  @override
  State<PulseInboxPage> createState() => _PulseInboxPageState();
}

class _PulseInboxPageState extends State<PulseInboxPage> {
  late final api = PulseApi(server: widget.server);
  late final _access = StudentAccess(
    linked: widget.server != null,
    session: widget.session,
    onSession: widget.onSession,
  );
  String? get cookie => _access.cookie;
  List<StudentRecord> students = [];
  final items = <String, InboxItem>{};
  final read = <String>{};
  int selected = 0;
  String next = '';
  bool busy = false, failed = false;
  String? _errorMessage;
  bool denied = false;
  @override
  void initState() {
    super.initState();
    if (cookie != null) load();
  }

  @override
  void dispose() {
    api.close();
    super.dispose();
  }

  Future<void> load({bool more = false, int? group}) async {
    if (busy) return;
    setState(() {
      busy = true;
      denied = false;
      failed = false;
      _errorMessage = null;
      if (group != null) {
        selected = group;
        items.clear();
        next = '';
      }
    });
    try {
      if (cookie == null) return;
      if (widget.forms && students.isEmpty) {
        students = await api.students(cookie!);
        if (!mounted || students.isEmpty) return;
      }
      final token = more ? next : '';
      final page = await api.inbox(
        cookie!,
        student: widget.forms ? students[selected].id : null,
        token: token,
      );
      if (!mounted) return;
      if (!more) {
        items.clear();
        read.clear();
      }
      for (final item in page.items) {
        items[item.id] = item;
      }
      next = page.next == token ? '' : page.next;
    } catch (e) {
      handleError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void handleError(Object e) {
    if (!mounted) return;
    failed = true;
    denied = widget.forms && e is PulseApiException && e.denied;
    if (denied) {
      items.clear();
      read.clear();
      next = '';
      return;
    }
    final handled = _access.handle(e);
    if (handled) {
      _errorMessage = null;
      students = [];
      selected = 0;
      items.clear();
      read.clear();
      next = '';
    } else {
      _errorMessage = switch (e) {
        PulseApiException(:final message) => trMessage(context, message),
        TimeoutException() => tr(
          context,
          'Запрос к Пульсу превысил время ожидания. Попробуйте ещё раз.',
          'The Pulse request timed out. Please try again.',
        ),
        _ => null,
      };
    }
  }

  Future<void> mark(String id, {bool earlier = false}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await api.readNotice(cookie!, id, earlier: earlier);
      read.addAll(earlier ? items.keys : [id]);
    } catch (e) {
      handleError(e);
      if (mounted) {
        CampusNotice.show(
          context,
          message: tr(
            context,
            'Не удалось отметить как прочитанное.',
            'Could not mark as read.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String status(int n) => switch (n) {
    1 => tr(context, 'Новый запрос', 'New request'),
    2 => tr(context, 'В обработке', 'In review'),
    3 => tr(context, 'Проверено', 'Reviewed'),
    4 => tr(context, 'Выполнено', 'Completed'),
    5 => tr(context, 'Отклонено', 'Rejected'),
    6 => tr(context, 'Удалено', 'Deleted'),
    7 => tr(context, 'В архиве', 'Archived'),
    _ => tr(context, 'Неизвестный статус', 'Unknown status'),
  };
  String date(DateTime? time) {
    if (time == null) return '';
    final l = MaterialLocalizations.of(context);
    return '${l.formatMediumDate(time)} · ${l.formatTimeOfDay(TimeOfDay.fromDateTime(time), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))}';
  }

  bool unread(InboxItem item) => item.unread && !read.contains(item.id);
  Widget card(InboxItem item) {
    final stamp = date(item.received);
    final title = item.title.isEmpty ? '№ ${item.number}' : item.title;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DashboardCard(
        child: widget.forms
            ? CampusListItem(
                headline: title,
                supportingText: [
                  '№ ${item.number} · ${status(item.status)}',
                  stamp,
                ].where((s) => s.isNotEmpty).join('\n'),
                showDivider: false,
                navigation: true,
                onTap: busy
                    ? null
                    : () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => _AnswersPage(
                            title: title,
                            description:
                                '№ ${item.number} · ${status(item.status)}',
                            getAnswers: () =>
                                api.applicationAnswers(cookie!, item.id),
                          ),
                        ),
                      ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    [
                      item.category,
                      stamp,
                    ].where((s) => s.isNotEmpty).join(' · '),
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: unread(item)
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (item.title.isNotEmpty)
                    Text(
                      item.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  if (item.body.isNotEmpty)
                    SelectionArea(child: Text(item.body)),
                  if (unread(item))
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: CampusButton.text(
                        onPressed: busy ? null : () => mark(item.id),
                        child: Text(
                          tr(context, 'Отметить прочитанным', 'Mark as read'),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.forms
        ? tr(context, 'Заявления МФЦ', 'MFC applications')
        : tr(context, 'Уведомления Пульса', 'Pulse inbox');
    return CampusScaffold(
      scrollBehind: true,
      appBar: CampusAppBar(
        title: Text(title),
        actions: [
          if (!widget.forms && !_access.needsAction)
            IconButton(
              tooltip: tr(context, 'Каналы уведомлений', 'Delivery channels'),
              icon: const Icon(Icons.tune_rounded),
              onPressed: busy
                  ? null
                  : () {
                      final session = cookie!;
                      Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) =>
                              PulseDeliveryPage(api: api, cookie: session),
                        ),
                      );
                    },
            ),
          IconButton(
            tooltip: tr(context, 'Обновить', 'Refresh'),
            onPressed: busy || _access.needsAction ? null : load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: TopBarScroll(
        builder: (inset) => ListView(
          padding: inset + const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            if (students.length > 1)
              AaPicker(
                label: tr(context, 'Группа', 'Group'),
                options: [
                  for (final (i, s) in students.indexed)
                    s.label.isEmpty ? '№ ${i + 1}' : s.label,
                ],
                selected: selected,
                onChanged: busy ? null : (i) => load(group: i),
              ),
            if (busy) const StudentServiceProgress(),
            if (!busy && _errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _errorMessage!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                  textAlign: TextAlign.center,
                ),
              ),
            if (!busy && denied)
              Text(
                tr(
                  context,
                  'Пульс не разрешил доступ к заявлениям МФЦ. Проверьте выбранный профиль или обратитесь в МФЦ.',
                  'Pulse denied access to MFC applications. Check your student profile or contact MFC.',
                ),
                textAlign: TextAlign.center,
              )
            else if (!busy && (cookie == null || failed))
              StudentAccessCard(access: _access, reload: () => load())
            else if (!busy && items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Center(
                  child: Text(tr(context, 'Нет записей', 'No records')),
                ),
              ),
            if (!widget.forms && items.values.any(unread))
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: CampusButton.text(
                  onPressed: busy
                      ? null
                      : () => mark(items.keys.first, earlier: true),
                  child: Text(tr(context, 'Прочитать все', 'Mark all as read')),
                ),
              ),
            const SizedBox(height: 10),
            for (final item in items.values)
              KeyedSubtree(key: ValueKey(item.id), child: card(item)),
            if (next.isNotEmpty)
              CampusButton.text(
                onPressed: busy ? null : () => load(more: true),
                child: Text(tr(context, 'Загрузить ещё', 'Load more')),
              ),
          ],
        ),
      ),
    );
  }
}

class _AnswersPage extends StatefulWidget {
  const _AnswersPage({
    required this.title,
    required this.description,
    required this.getAnswers,
  });
  final String title, description;
  final Future<List<FormAnswer>> Function() getAnswers;
  @override
  State<_AnswersPage> createState() => _AnswersState();
}

class _AnswersState extends State<_AnswersPage> {
  late Future<List<FormAnswer>> result = widget.getAnswers();
  @override
  Widget build(BuildContext context) => CampusScaffold(
    scrollBehind: true,
    appBar: CampusAppBar(title: Text(widget.description)),
    body: FutureBuilder(
      future: result,
      builder: (context, snapshot) => TopBarScroll(
        builder: (inset) => ListView(
          padding: inset + const EdgeInsets.all(20),
          children: [
            Text(
              widget.title,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            if (snapshot.hasError)
              CampusButton.text(
                onPressed: () => setState(() => result = widget.getAnswers()),
                child: Text(tr(context, 'Повторить', 'Retry')),
              )
            else if (!snapshot.hasData)
              const CampusProgress.compact()
            else if (snapshot.requireData.isEmpty)
              Text(tr(context, 'Нет записей', 'No records'))
            else
              DashboardCard(
                child: SelectionArea(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, a) in snapshot.requireData.indexed) ...[
                        if (i > 0) const Divider(height: 28),
                        Text(
                          a.name,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: Theme.of(context).colorScheme.primary,
                              ),
                        ),
                        const SizedBox(height: 6),
                        Text(a.value),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
