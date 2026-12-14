import 'package:antiattendance/frontend/typography.dart';
import 'package:material_ui/material_ui.dart';

import 'campus_design.dart';
import 'aa_id.dart';
import 'server_sessions.dart';
import 'server_schedule_cache.dart';
import 'campus_maps_page.dart';
import 'frontend/flclashx/button.dart';
import 'frontend/flclashx/chip.dart';
import 'frontend/flclashx/icons/app_glyphs.dart';
import 'frontend/flclashx/icons/glyph_icon.dart';
import 'frontend/flclashx/shape.dart';
import 'frontend/dashboard_card.dart';
import 'frontend/page_layout.dart';
import 'group_picker_page.dart';
import 'l10n.dart';
import 'schedule_api.dart';
import 'server_api.dart';
import 'server_workspace.dart' show ServerMessage, serverError;

class ServerScheduleSearch extends ScheduleApi {
  ServerScheduleSearch(this.api);
  final AaServerApi api;
  @override
  Future<List<ScheduleGroup>> searchGroups(String query) async => [
    for (final row in serverRows((await api.searchGroups(query))['groups']))
      if (row['id'] is int && row['name'] is String)
        ScheduleGroup(id: row['id'] as int, name: row['name'] as String),
  ];
}

class ServerSchedulePage extends StatefulWidget {
  const ServerSchedulePage({
    super.key,
    required this.api,
    required this.active,
    this.cache,
    this.now,
    this.initialDate,
    this.openChanges,
  });
  final AaServerApi api;
  final bool active;
  final ServerScheduleCache? cache;
  final DateTime Function()? now;
  final DateTime? initialDate;
  final VoidCallback? openChanges;
  @override
  State<ServerSchedulePage> createState() => ServerSchedulePageState();
}

class ServerSchedulePageState extends State<ServerSchedulePage> {
  Map<String, dynamic>? _data;
  String? _error;
  int _day = 0;
  DateTime _currentMonday() {
    final now = (widget.now?.call() ?? DateTime.now()).toUtc().add(
      const Duration(hours: 3),
    );
    return DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));
  }

  late DateTime _weekMonday = _currentMonday();
  int get _week => _weekMonday.difference(_currentMonday()).inDays ~/ 7;
  set _week(int value) =>
      _weekMonday = _currentMonday().add(Duration(days: value * 7));
  int? _group;
  bool _busy = false, _routeOpen = false;
  int _generation = 0;
  int? _loadedGroup;
  DateTime? _loadedMonday;
  DateTime? _cachedAt, _lastLoadedAt;
  late final _cache = widget.cache ?? ServerScheduleCache();
  String? get _cacheScope {
    final user = AaId.session;
    if (user == null) return null;
    return '${widget.api.client.base.origin}|${user.userId}|${user.groupId}|${_group ?? widget.api.client.groupId}';
  }

  @override
  void initState() {
    super.initState();
    final date = widget.initialDate;
    if (date != null) {
      _weekMonday = DateTime.utc(
        date.year,
        date.month,
        date.day,
      ).subtract(Duration(days: date.weekday - 1));
    }
    if (widget.active) refresh();
  }

  @override
  void didUpdateWidget(ServerSchedulePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) refresh();
  }

  Future<void> refresh({bool goToToday = false}) async {
    final previousDays = serverRows(_data?['days']);
    final previousDate = previousDays.isEmpty
        ? null
        : previousDays[_day]['date'];
    final sameContext = _loadedMonday == _weekMonday && _loadedGroup == _group;
    final generation = ++_generation;
    final scope = _cacheScope;
    final requestedWeek = _week;
    final requestedMonday = _weekMonday.toIso8601String().substring(0, 10);
    setState(() => _busy = true);
    try {
      if (scope != null && (_data == null || !sameContext)) {
        final saved = await _cache.load(
          scope,
          requestedWeek,
          monday: requestedMonday,
        );
        if (!mounted || generation != _generation) return;
        if (saved != null) {
          setState(() {
            _data = saved.data;
            _cachedAt = _lastLoadedAt = saved.savedAt;
            _loadedMonday = _weekMonday;
            _loadedGroup = _group;
            final cachedDays = serverRows(_data?['days']);
            final today = (widget.now?.call() ?? DateTime.now())
                .toUtc()
                .add(const Duration(hours: 3))
                .toIso8601String()
                .substring(0, 10);
            _day = cachedDays.indexWhere((d) => d['date'] == today);
            if (_day < 0) _day = 0;
          });
        }
      }
      final data = await widget.api.schedule(week: _week, group: _group);
      if (!mounted || generation != _generation) return;
      final days = serverRows(data['days']);
      setState(() {
        _data = data;
        _cachedAt = null;
        _lastLoadedAt = DateTime.now();
        _error = null;
        final retained = sameContext && !goToToday
            ? days.indexWhere((d) => d['date'] == previousDate)
            : -1;
        _day = retained >= 0
            ? retained
            : _week == 0 && days.any((d) => d['today'] == true)
            ? days.indexWhere((d) => d['today'] == true)
            : 0;
        if (_loadedMonday == null && widget.initialDate != null) {
          final target = widget.initialDate!.toIso8601String().substring(0, 10);
          final index = days.indexWhere((d) => d['date'] == target);
          if (index >= 0) _day = index;
        }
        _loadedMonday = _weekMonday;
        _loadedGroup = _group;
        _day = _day.clamp(0, days.isEmpty ? 0 : days.length - 1);
      });
      if (scope != null) {
        try {
          await _cache.save(
            scope,
            requestedWeek,
            data,
            monday: requestedMonday,
          );
        } catch (_) {}
      }
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() {
          _error = serverError(context, error);
          if (error is SessionServerException &&
              [401, 403].contains(error.status)) {
            _data = null;
            _cachedAt = _lastLoadedAt = null;
          }
          if (_data != null) _cachedAt = _lastLoadedAt;
          // Existing lessons must keep the week/group they were loaded for.
          if (_data != null) {
            _weekMonday = _loadedMonday ?? _currentMonday();
            _group = _loadedGroup;
          }
        });
        if (scope != null &&
            error is SessionServerException &&
            [401, 403].contains(error.status)) {
          try {
            await _cache.clear(scope);
          } catch (_) {}
        }
      }
    } finally {
      if (mounted && generation == _generation) {
        final count = serverRows(_data?['days']).length;
        setState(() {
          if (_requestedDay != null &&
              count > 0 &&
              _loadedMonday?.toIso8601String().startsWith(requestedMonday) ==
                  true) {
            _day = _requestedDay!.clamp(0, count - 1);
          }
          _requestedDay = null;
          _busy = false;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              generation == _generation &&
              _pages.hasClients &&
              _pages.positions.length == 1) {
            _pages.jumpToPage(_day + 1);
          }
        });
      }
    }
  }

  Future<void> _chooseGroup() async {
    if (_busy || _routeOpen) return;
    _routeOpen = true;
    final search = ServerScheduleSearch(widget.api);
    try {
      final group = await Navigator.of(context).push<ScheduleGroup>(
        MaterialPageRoute(builder: (_) => GroupPickerPage(api: search)),
      );
      if (mounted && group != null) {
        setState(() {
          _group = group.id;
          _week = 0;
        });
        await refresh();
      }
    } finally {
      _routeOpen = false;
      search.close();
    }
  }

  Future<void> _openMap({String? room}) async {
    if (_routeOpen) return;
    _routeOpen = true;
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => CampusMapsPage(room: room ?? '')),
      );
    } finally {
      _routeOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final days = serverRows(_data?['days']);
    final commands = TonalButtonGroup(
      size: TonalButtonSize.docked,
      children: [
        IconButton(
          tooltip: tr(context, 'Сегодня', 'Today'),
          icon: const Icon(Icons.today_outlined),
          onPressed: _busy
              ? null
              : () {
                  setState(() => _week = 0);
                  refresh(goToToday: true);
                },
        ),
        if (widget.openChanges != null)
          IconButton(
            tooltip: tr(context, 'Изменения расписания', 'Schedule changes'),
            icon: const Icon(Icons.edit_calendar_outlined),
            onPressed: widget.openChanges,
          ),
        IconButton(
          tooltip: tr(context, 'Карты', 'Maps'),
          icon: const Icon(Icons.map_outlined),
          onPressed: _openMap,
        ),
        IconButton(
          tooltip: tr(context, 'Обновить', 'Refresh'),
          icon: const GlyphIcon(AppGlyphs.refresh),
          onPressed: _busy ? null : refresh,
        ),
      ],
    );
    final pageInsets = AaPageLayout.insets(context);
    return Column(
      children: [
        Padding(
          padding: pageInsets.copyWith(bottom: 0),
          child: Column(
            children: [
              DashboardCard(
                padding: EdgeInsets.zero,
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    final inline =
                        bounds.maxWidth >=
                            (widget.openChanges == null ? 325 : 385) &&
                        MediaQuery.textScalerOf(context).scale(16) <= 21;
                    final group = CampusListItem(
                      showDivider: false,
                      headline:
                          '${_data?['group_name'] ?? tr(context, 'Выбрать группу', 'Choose a group')}',
                      leading: const GlyphIcon(AppGlyphs.profiles),
                      navigation: true,
                      onTap: _busy ? null : _chooseGroup,
                    );
                    if (inline) {
                      return Row(
                        children: [
                          Expanded(child: group),
                          commands,
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        group,
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: commands,
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),

              if (days.isNotEmpty) _dayStrip(days),
              if (_busy) const CampusProgress.linear(),
            ],
          ),
        ),
        Expanded(
          child: days.isEmpty
              ? _list(const [], false)
              : PageView.builder(
                  key: ValueKey((_loadedMonday, _loadedGroup, days.length)),
                  controller: _pages,
                  itemCount: days.length + 2,
                  physics: _busy
                      ? const NeverScrollableScrollPhysics()
                      : const PageScrollPhysics(),
                  onPageChanged: (page) {
                    if (page >= 1 && page <= days.length) {
                      setState(() => _day = page - 1);
                    }
                  },
                  itemBuilder: (context, page) {
                    if (page == 0 || page > days.length) {
                      return const Center(child: CampusProgress.compact());
                    }
                    return _list(serverRows(days[page - 1]['lessons']), true);
                  },
                ),
        ),
      ],
    );
  }

  late final _pages = PageController(initialPage: _day + 1, keepPage: false)
    ..addListener(_trackPage);
  int? _requestedDay;

  void _trackPage() {
    if (!_pages.hasClients || _pages.positions.length != 1 || _busy) return;
    final count = serverRows(_data?['days']).length;
    final page = _pages.page;
    if (page == null || count == 0) return;
    if (page <= 0 || page >= count + 1) {
      final direction = page <= 0 ? -1 : 1;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_busy && _pages.hasClients && _pages.page == page) {
          _shiftWeek(direction, direction < 0 ? 6 : 0);
        }
      });
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _shiftWeek(int delta, int day) {
    if (_busy) return;
    if ((_week + delta).abs() > 30) {
      if (_pages.hasClients) _pages.jumpToPage(_day + 1);
      return;
    }
    _requestedDay = day;
    _week += delta;
    refresh();
  }

  void _go(int index) {
    if (_busy || !_pages.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(index + 1);
    } else {
      _pages.animateToPage(
        index + 1,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  double _drag = 0;
  Widget _dayStrip(List<Map<String, dynamic>> days) {
    final colors = Theme.of(context).colorScheme;
    final strings = MaterialLocalizations.of(context);
    final height = MediaQuery.textScalerOf(context).scale(32) + 34;
    return Column(
      children: [
        Row(
          children: [
            IconButton(
              icon: const GlyphIcon(AppGlyphs.chevronBack),
              tooltip: tr(context, 'Предыдущий день', 'Previous day'),
              onPressed: _busy || (_week <= -30 && _day == 0)
                  ? null
                  : () => _go(_day - 1),
            ),
            Expanded(
              child: Text(
                _dateLabel(context, days[_day]['date']),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            IconButton(
              icon: const GlyphIcon(AppGlyphs.chevronForward),
              tooltip: tr(context, 'Следующий день', 'Next day'),
              onPressed: _busy || (_week >= 30 && _day == days.length - 1)
                  ? null
                  : () => _go(_day + 1),
            ),
          ],
        ),
        GestureDetector(
          onHorizontalDragStart: (_) => _drag = 0,
          onHorizontalDragUpdate: (event) => _drag += event.delta.dx,
          onHorizontalDragEnd: (event) {
            final distance = _drag + event.velocity.pixelsPerSecond.dx * .08;
            if (distance.abs() > 36) _shiftWeek(distance < 0 ? 1 : -1, _day);
          },
          child: SizedBox(
            height: height,
            child: AnimatedBuilder(
              animation: _pages,
              builder: (context, _) {
                final position =
                    _pages.positions.length == 1 &&
                        _pages.position.hasContentDimensions
                    ? (_pages.page ?? (_day + 1)) - 1
                    : _day.toDouble();
                return Stack(
                  children: [
                    Align(
                      alignment: Alignment(
                        days.length == 1
                            ? 0
                            : (2 * position / (days.length - 1) - 1).clamp(
                                -1,
                                1,
                              ),
                        0,
                      ),
                      child: FractionallySizedBox(
                        widthFactor: 1 / days.length,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.primary,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (final (index, day) in days.indexed)
                          Expanded(
                            child: Builder(
                              builder: (context) {
                                final date =
                                    DateTime.tryParse('${day['date']}') ??
                                    _weekMonday.add(Duration(days: index));
                                final color = Color.lerp(
                                  colors.onSurface,
                                  colors.onPrimary,
                                  (1 - (position - index).abs()).clamp(0, 1),
                                );
                                return Semantics(
                                  button: true,
                                  selected: index == _day,
                                  label: strings.formatFullDate(date),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(24),
                                    onTap: () => _go(index),
                                    child: Center(
                                      child: ExcludeSemantics(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                strings.narrowWeekdays[date
                                                        .weekday %
                                                    7],
                                                style: TextStyle(
                                                  color: color,
                                                  fontSize: 12,
                                                ),
                                              ),
                                              Text(
                                                '${date.day}',
                                                style: TextStyle(
                                                  color: color,
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _list(
    List<Map<String, dynamic>> lessons,
    bool loaded,
  ) => CampusRefresh(
    onRefresh: refresh,
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: AaPageLayout.insets(context),
      children: [
        if (_cachedAt != null)
          ServerMessage(
            isError: false,
            message: trf(
              context,
              'Сохранённое расписание · {time}. Потяните вниз, чтобы обновить.',
              'Saved schedule · {time}. Pull down to refresh.',
              {
                'time':
                    '${MaterialLocalizations.of(context).formatShortDate(_cachedAt!.toLocal())} ${TimeOfDay.fromDateTime(_cachedAt!.toLocal()).format(context)}',
              },
            ),
          ),
        if (_error != null && _cachedAt == null)
          ServerMessage(message: _error!),
        if (_data?['schedule_error'] != null)
          ServerMessage(message: '${_data!['schedule_error']}'),

        if (loaded) ...[
          for (final lesson in lessons)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: DashboardCard(
                radius: AppRadius.xl,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CommonChip(label: '${lesson['start']}–${lesson['end']}'),
                    const SizedBox(height: 8),
                    AaText('${lesson['subject']}', role: AaType.heading),
                    const SizedBox(height: 8),
                    if ([
                      lesson['type'],
                      lesson['teacher'],
                    ].whereType<String>().any((v) => v.trim().isNotEmpty))
                      AaText(
                        [lesson['type'], lesson['teacher']]
                            .whereType<String>()
                            .where((v) => v.trim().isNotEmpty)
                            .join(' · '),
                        color: context.appearance.secondary,
                      ),
                    if ('${lesson['location'] ?? ''}'.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: TonalButton(
                          glyph: AppGlyphs.pin,
                          onPressed: () =>
                              _openMap(room: '${lesson['location']}'),
                          label: '${lesson['location']}',
                        ),
                      ),
                  ],
                ),
              ),
            ),
          if (lessons.isEmpty && !_busy && _data?['schedule_error'] == null)
            AaEmptyState(
              title: tr(context, 'Свободный день', 'A free day'),
              detail: tr(
                context,
                'На этот день занятий нет.',
                'No classes on this day.',
              ),
            ),
        ],
      ],
    ),
  );
}

String _dateLabel(BuildContext context, Object? value) {
  final date = value is String ? DateTime.tryParse(value) : null;
  return date == null
      ? '—'
      : MaterialLocalizations.of(context).formatMediumDate(date);
}
