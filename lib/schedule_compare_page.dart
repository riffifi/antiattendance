import 'package:material_ui/material_ui.dart';

import 'campus_design.dart';
import 'frontend/dashboard_card.dart';
import 'frontend/flclashx/button.dart';
import 'frontend/flclashx/icons/app_glyphs.dart';
import 'frontend/flclashx/icons/glyph_icon.dart';
import 'frontend/material_controls.dart';
import 'frontend/page_layout.dart';
import 'frontend/typography.dart';
import 'group_picker_page.dart';
import 'l10n.dart';
import 'schedule_api.dart';
import 'server_api.dart';
import 'server_schedule_page.dart' show ServerScheduleSearch;

DateTime _currentWeek() {
  final now = DateTime.now().toUtc().add(const Duration(hours: 3));
  return DateTime.utc(now.year, now.month, now.day - now.weekday + 1);
}

class _ServerCompareSchedule extends ServerScheduleSearch {
  _ServerCompareSchedule(super.api);

  @override
  Future<List<ScheduleLesson>> lessonsForWeek(
    int groupId,
    DateTime weekStart, {
    bool refresh = false,
  }) async {
    final week = weekStart.difference(_currentWeek()).inDays ~/ 7;
    final data = await api.schedule(week: week, group: groupId);
    final monday = weekStart.toIso8601String().substring(0, 10);
    if (data['schedule_error'] != null ||
        data['group_id'] != groupId ||
        data['monday'] != monday) {
      throw const FormatException(
        'Schedule is unavailable for this group and week.',
      );
    }
    return [
      for (final day in serverRows(data['days']))
        for (final (index, lesson) in serverRows(day['lessons']).indexed)
          ScheduleLesson(
            key: '$groupId:${day['date']}:$index',
            groupId: groupId,
            start: DateTime.parse('${day['date']}T${lesson['start']}:00Z'),
            end: DateTime.parse('${day['date']}T${lesson['end']}:00Z'),
            subject: lesson['subject'] as String,
            type: lesson['type'] as String? ?? '',
            location: lesson['location'] as String? ?? '',
            teachers: lesson['teacher'] as String? ?? '',
          ),
    ];
  }
}

class ScheduleComparePage extends StatefulWidget {
  const ScheduleComparePage({super.key, this.api, this.server});
  final ScheduleApi? api;
  final AaServerApi? server;

  @override
  State<ScheduleComparePage> createState() => _ScheduleComparePageState();
}

class _ScheduleComparePageState extends State<ScheduleComparePage> {
  late final _api =
      widget.api ??
      (widget.server == null
          ? ScheduleApi()
          : _ServerCompareSchedule(widget.server!));
  final _groups = List<ScheduleGroup?>.filled(2, null);
  List<List<ScheduleLesson>>? _lessons;
  bool _loading = false, _choosing = false, _failed = false;
  int _request = 0;
  late DateTime _week = _currentWeek();
  int _day = 0;

  @override
  void dispose() {
    if (widget.api == null) _api.close();
    super.dispose();
  }

  Future<void> _choose(int slot) async {
    if (_choosing) return;
    _choosing = true;
    final group = await Navigator.of(context).push<ScheduleGroup>(
      MaterialPageRoute(builder: (_) => GroupPickerPage(api: _api)),
    );
    _choosing = false;
    if (!mounted || group == null || group.id == _groups[slot]?.id) return;
    if (group.id == _groups[1 - slot]?.id) {
      CampusNotice.show(
        context,
        message: tr(
          context,
          'Выберите другую группу.',
          'Choose a different group.',
        ),
      );
      return;
    }
    setState(() => _groups[slot] = group);
    await _load();
  }

  Future<void> _load() async {
    final groups = _groups.whereType<ScheduleGroup>().toList();
    if (groups.length != 2) return;
    final request = ++_request;
    final week = _week;
    setState(() {
      _loading = true;
      _failed = false;
      _lessons = null;
    });
    try {
      final result = await Future.wait([
        for (final group in groups) _api.lessonsForWeek(group.id, week),
      ]);
      if (mounted && request == _request) setState(() => _lessons = result);
    } catch (_) {
      if (mounted && request == _request) setState(() => _failed = true);
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  void _shift(int weeks) {
    setState(() => _week = _week.add(Duration(days: weeks * 7)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final day = _week.add(Duration(days: _day));
    String time(DateTime value) => localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(value),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final lessons = _lessons;
    return CampusScaffold(
      scrollBehind: true,
      appBar: CampusAppBar(
        title: Text(tr(context, 'Сравнить расписания', 'Compare schedules')),
      ),
      body: CampusPageBody(
        child: TopBarScroll(
          builder: (inset) => ListView(
            padding: inset + AaPageLayout.insets(context),
            children: [
              DashboardCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var slot = 0; slot < _groups.length; slot++)
                      CampusListItem(
                        headline:
                            _groups[slot]?.name ??
                            (slot == 0
                                ? tr(context, 'Первая группа', 'First group')
                                : tr(context, 'Вторая группа', 'Second group')),
                        supportingText: tr(
                          context,
                          'Выбрать группу',
                          'Choose group',
                        ),
                        navigation: true,
                        showDivider: slot == 0,
                        onTap: () => _choose(slot),
                      ),
                  ],
                ),
              ),
              if (_groups.every((group) => group != null)) ...[
                const SizedBox(height: 12),
                TonalButtonTheme(
                  size: TonalButtonSize.docked,
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: tr(context, 'Прошлая неделя', 'Previous week'),
                        icon: const GlyphIcon(AppGlyphs.chevronBack),
                        onPressed:
                            _week.difference(_currentWeek()).inDays <= -210
                            ? null
                            : () => _shift(-1),
                      ),
                      Expanded(
                        child: AaText(
                          '${localizations.formatShortDate(_week)} – ${localizations.formatShortDate(_week.add(const Duration(days: 6)))}',
                          textAlign: TextAlign.center,
                        ),
                      ),
                      IconButton(
                        tooltip: tr(context, 'Следующая неделя', 'Next week'),
                        icon: const GlyphIcon(AppGlyphs.chevronForward),
                        onPressed:
                            _week.difference(_currentWeek()).inDays >= 210
                            ? null
                            : () => _shift(1),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                AaPicker(
                  label: tr(context, 'День', 'Day'),
                  options: [
                    for (var offset = 0; offset < 7; offset++)
                      localizations.formatMediumDate(
                        _week.add(Duration(days: offset)),
                      ),
                  ],
                  selected: _day,
                  onChanged: (value) => setState(() => _day = value),
                ),
              ],
              if (_loading) const CampusProgress.compact(),
              if (_failed)
                AaEmptyState(
                  title: tr(
                    context,
                    'Расписание недоступно',
                    'Schedule unavailable',
                  ),
                  detail: tr(
                    context,
                    'Проверьте подключение и повторите попытку.',
                    'Check your connection and try again.',
                  ),
                  action: TonalButton(
                    glyph: AppGlyphs.refresh,
                    label: tr(context, 'Повторить', 'Retry'),
                    onPressed: _load,
                  ),
                ),
              if (lessons != null)
                for (var slot = 0; slot < lessons.length; slot++) ...[
                  AaSectionHeading(
                    title: _groups[slot]!.name,
                    lowercase: false,
                  ),
                  DashboardCard(
                    padding: EdgeInsets.zero,
                    child: Builder(
                      builder: (context) {
                        final daily = lessons[slot]
                            .where(
                              (lesson) =>
                                  !lesson.start.isBefore(day) &&
                                  lesson.start.isBefore(
                                    day.add(const Duration(days: 1)),
                                  ),
                            )
                            .toList();
                        if (daily.isEmpty) {
                          return CampusListItem(
                            headline: tr(context, 'Нет занятий', 'No classes'),
                            showDivider: false,
                          );
                        }
                        return Column(
                          children: [
                            for (final (index, lesson) in daily.indexed)
                              CampusListItem(
                                headline: lesson.subject,
                                supportingText: [
                                  '${time(lesson.start)}–${time(lesson.end)}',
                                  if (lesson.location.isNotEmpty)
                                    lesson.location,
                                ].join(' · '),
                                showDivider: index < daily.length - 1,
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
            ],
          ),
        ),
      ),
    );
  }
}
