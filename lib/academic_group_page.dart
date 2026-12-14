import 'package:material_ui/material_ui.dart';

import 'campus_design.dart';
import 'frontend/dashboard_card.dart';
import 'frontend/material_controls.dart';
import 'l10n.dart';
import 'pulse_api.dart';
import 'server_sessions.dart';
import 'student_access.dart';

class AcademicGroupPage extends StatefulWidget {
  const AcademicGroupPage({
    super.key,
    required this.server,
    required this.session,
    required this.onSession,
  });
  final SessionServerClient? server;
  final String? session;
  final ValueChanged<String?> onSession;
  @override
  State<AcademicGroupPage> createState() => _GroupState();
}

class _GroupState extends State<AcademicGroupPage> {
  late final api = PulseApi(server: widget.server);
  late final access = StudentAccess(
    linked: widget.server != null,
    session: widget.session,
    onSession: widget.onSession,
  );
  List<StudyGroup> groups = [];
  int selected = 0;
  GroupInfo? info;
  bool busy = false, failed = false;
  String query = '';
  @override
  void initState() {
    super.initState();
    if (access.cookie != null) load();
  }

  @override
  void dispose() {
    api.close();
    super.dispose();
  }

  Future<void> load({int? index}) async {
    final cookie = access.cookie;
    if (cookie == null || busy) return;
    final prior = groups.isEmpty ? null : groups[selected].id;
    setState(() {
      busy = true;
      failed = false;
      info = null;
      query = '';
    });
    try {
      if (index == null) {
        final updated = await api.studyGroups(cookie);
        if (!mounted) return;
        groups = updated;
        selected = groups.indexWhere((g) => g.id == prior);
        if (selected < 0) selected = 0;
      } else {
        selected = index;
      }
      if (groups.isNotEmpty) {
        info = await api.groupInfo(cookie, groups[selected]);
      }
    } catch (e) {
      if (!mounted) return;
      failed = true;
      if (access.handle(e)) {
        groups = [];
        selected = 0;
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final data = info;
    final group = groups.isEmpty ? null : groups[selected];
    final members = data?.students
        ?.where((n) => n.toLowerCase().contains(query))
        .toList();
    Widget contact(String label, String details) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
          SelectableText(details, style: theme.textTheme.bodyLarge),
        ],
      ),
    );
    return CampusScaffold(
      scrollBehind: true,
      appBar: CampusAppBar(
        title: Text(tr(context, 'Учебная группа', 'Academic group')),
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
          padding: inset + const EdgeInsets.fromLTRB(16, 6, 16, 36),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            if (groups.length > 1)
              AaPicker(
                label: tr(context, 'Группа', 'Group'),
                options: [for (final g in groups) g.name],
                selected: selected,
                onChanged: busy ? null : (i) => load(index: i),
              ),
            if (busy)
              const StudentServiceProgress()
            else if (failed || access.needsAction)
              StudentAccessCard(access: access, reload: () => load())
            else if (data == null || group == null)
              Center(child: Text(tr(context, 'Нет записей', 'No records')))
            else ...[
              DashboardCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(group.name, style: theme.textTheme.headlineSmall),
                    if (group.number.isNotEmpty)
                      SelectableText(
                        group.number,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    if (data.program.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          data.program,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    for (final d in data.departments)
                      Text(
                        d,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    if (data.curator.isNotEmpty)
                      contact(
                        tr(context, 'Куратор', 'Group adviser'),
                        data.curator,
                      ),
                    if (data.head.isNotEmpty)
                      contact(
                        tr(context, 'Заведующий кафедрой', 'Department head'),
                        data.head,
                      ),
                    if (data.office.isNotEmpty)
                      contact(
                        tr(context, 'Учебный отдел', 'Academic office'),
                        data.office,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              Text(
                [
                  tr(context, 'Список группы', 'Classmates'),
                  if (data.students != null) '${data.students!.length}',
                ].join(' · '),
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              if (members == null)
                Text(
                  tr(
                    context,
                    'Пульс не предоставил список группы.',
                    'Pulse has not shared a class list.',
                  ),
                )
              else ...[
                if (data.students!.isNotEmpty)
                  CampusTextField(
                    label: tr(context, 'Поиск', 'Search'),
                    leading: const Icon(Icons.search_rounded),
                    onChanged: (v) =>
                        setState(() => query = v.trim().toLowerCase()),
                  ),
                if (members.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      query.isEmpty
                          ? tr(context, 'Нет записей', 'No records')
                          : tr(
                              context,
                              'Ничего не найдено',
                              'No matches found',
                            ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                for (final name in members)
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Text(name, style: theme.textTheme.bodyLarge),
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
