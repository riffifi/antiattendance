import 'package:material_ui/material_ui.dart';

import 'campus_design.dart';
import 'frontend/dashboard_card.dart';
import 'frontend/material_controls.dart';
import 'frontend/flclashx/icons/app_glyphs.dart';
import 'frontend/flclashx/icons/glyph_icon.dart';
import 'l10n.dart';
import 'pulse_api.dart';
import 'server_sessions.dart';
import 'student_access.dart';

class StudyLanguagePage extends StatefulWidget {
  const StudyLanguagePage({
    super.key,
    required this.server,
    required this.session,
    required this.onSession,
  });
  final SessionServerClient? server;
  final String? session;
  final ValueChanged<String?> onSession;
  @override
  State<StudyLanguagePage> createState() => _StudyLanguagePageState();
}

class _StudyLanguagePageState extends State<StudyLanguagePage> {
  late final api = PulseApi(server: widget.server);
  late final access = StudentAccess(
    linked: widget.server != null,
    session: widget.session,
    onSession: widget.onSession,
  );
  List<StudentRecord> students = [];
  int group = 0, draft = 0;
  LanguageChoice? choice;
  bool busy = false, failed = false, archived = false, saved = false;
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

  Future<void> load({int? index, bool save = false}) async {
    final cookie = access.cookie;
    if (busy || cookie == null) return;
    setState(() {
      busy = true;
      failed = false;
      saved = false;
      archived = false;
    });
    try {
      if (index == null && !save) {
        final previous = students.isEmpty ? null : students[group].id;
        students = await api.students(cookie);
        group = students.indexWhere((s) => s.id == previous);
        if (group < 0) group = 0;
      } else if (index != null) {
        group = index;
      }
      if (!mounted || students.isEmpty) return;
      final id = students[group].id;
      if (save) {
        if (choice?.editable != true ||
            draft == 0 ||
            draft == choice?.language) {
          return;
        }
        archived = !await api.saveStudyLanguage(cookie, id, draft);
        if (!mounted || archived) return;
      }
      choice = await api.studyLanguage(cookie, id);
      saved = save && choice?.language == draft;
      draft = choice?.language ?? 0;
    } catch (error) {
      if (!mounted) return;
      failed = !access.handle(error);
      choice = null;
      students = [];
      group = 0;
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = tr(context, 'Иностранный язык', 'Foreign language');
    final names = [
      tr(context, 'Язык не выбран', 'No language selected'),
      tr(context, 'Английский', 'English'),
      tr(context, 'Французский', 'French'),
      tr(context, 'Немецкий', 'German'),
      tr(context, 'Русский как иностранный', 'Russian as a foreign language'),
      tr(context, 'Китайский', 'Chinese'),
    ];
    final current = choice;
    final editable = current?.editable == true && !archived;
    return CampusScaffold(
      scrollBehind: true,
      appBar: CampusAppBar(
        title: Text(title),
        actions: [
          IconButton(
            tooltip: tr(context, 'Обновить', 'Refresh'),
            onPressed: busy || access.needsAction ? null : () => load(),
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
                selected: group,
                onChanged: busy ? null : (i) => load(index: i),
              ),
            if (busy)
              const StudentServiceProgress()
            else if (failed || access.needsAction)
              StudentAccessCard(access: access, reload: () => load())
            else ...[
              DashboardCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        GlyphIcon(AppGlyphs.language, size: 26),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            students.isEmpty
                                ? tr(
                                    context,
                                    'Нет данных об обучении',
                                    'No student records',
                                  )
                                : current == null
                                ? tr(
                                    context,
                                    'Выбор языка не требуется',
                                    'No selection required',
                                  )
                                : names[current.language],
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                      ],
                    ),
                    if (students.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      if (students.length == 1 &&
                          students.first.label.isNotEmpty)
                        Text(students.first.label),
                      if (archived)
                        Text(
                          tr(
                            context,
                            'Запись в архиве. Изменения недоступны.',
                            'Archived record. Changes are disabled.',
                          ),
                        )
                      else if (current == null)
                        Text(
                          tr(
                            context,
                            'Если нужно выбрать язык, обратитесь на кафедру иностранных языков.',
                            'Contact the language department if you need to choose a language.',
                          ),
                        )
                      else if (!editable)
                        SelectableText(
                          tr(
                            context,
                            'Выбор закрыт. Если язык указан неверно, напишите на shovgenin@mirea.ru.',
                            'Selection is closed. To correct your language, contact shovgenin@mirea.ru.',
                          ),
                        ),
                      if (saved)
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            tr(context, 'Язык сохранён', 'Language saved'),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              if (editable) ...[
                const SizedBox(height: 16),
                DashboardCard(
                  child: Column(
                    children: [
                      for (int i = 1; i < names.length; i++)
                        CampusListItem(
                          headline: names[i],
                          selected: draft == i,
                          showDivider: i < names.length - 1,
                          leading: Icon(
                            draft == i
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_unchecked_rounded,
                            color: draft == i
                                ? Theme.of(context).colorScheme.primary
                                : null,
                          ),
                          onTap: () => setState(() {
                            draft = i;
                            saved = false;
                          }),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                CampusButton.filled(
                  onPressed: draft == current?.language || draft == 0
                      ? null
                      : () => load(save: true),
                  child: Text(tr(context, 'Сохранить', 'Save')),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
