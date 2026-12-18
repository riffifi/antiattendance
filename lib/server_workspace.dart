import 'edition.dart';
import 'about_page.dart';
import 'semester_coursework.dart';
import 'university_directory_page.dart';
import 'pulse_inbox_page.dart';
import 'study_language_page.dart';
import 'schedule_changes_page.dart';
import 'academic_page.dart';
import 'equipment_page.dart';
import 'campus_maps_page.dart';
import 'server_profile_page.dart';
import 'schedule_compare_page.dart';
import 'dock_items.dart';
import 'debug_menu_page.dart';
import 'quick_pass.dart';
import 'frontend/campus_glyphs.dart';
import 'frontend/dashboard_card.dart';
import 'frontend/flclashx/icons/app_glyphs.dart';
import 'frontend/flclashx/icons/glyph_icon.dart';
import 'frontend/flclashx/navigation_dock.dart' show ElasticPress;
import 'frontend/flclashx/shape.dart';

import 'package:antiattendance/frontend/material_controls.dart';
import 'package:antiattendance/frontend/typography.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'aa_id.dart';
import 'app_settings.dart';
import 'app_theme.dart';
import 'campus_design.dart';
import 'campus_services_page.dart';
import 'frontend/page_layout.dart';
import 'l10n.dart';
import 'screen_navigation.dart';
import 'server_api.dart';
import 'server_login_page.dart';
import 'server_passes_page.dart';
import 'server_qr_scanner.dart';
import 'server_schedule_page.dart';
import 'server_sessions.dart';
import 'server_today_page.dart';
import 'session_server_page.dart';
import 'settings_page.dart';
import 'sensitive_data.dart';
import 'update_service.dart';

/// Production application for the server-owned API. Old local Pulse workflows
/// remain isolated from this shell and are never used as a network fallback.
class ServerWorkspace extends StatefulWidget {
  const ServerWorkspace({
    super.key,
    this.accent = AppAccent.teal,
    this.onAccentChanged,
    this.client,
    required this.settings,
    this.language,
    required this.onLanguageChanged,
    required this.themeMode,
    required this.onThemeModeChanged,
    this.updates,
  });
  final SessionServerClient? client;
  final AppSettingsStore settings;
  final String? language;
  final ValueChanged<String?> onLanguageChanged;
  final AppAccent accent;
  final ValueChanged<AppAccent>? onAccentChanged;
  final AppThemeMode themeMode;
  final ValueChanged<AppThemeMode> onThemeModeChanged;
  final UpdateController? updates;
  @override
  State<ServerWorkspace> createState() => _ServerWorkspaceState();
}

class _ServerWorkspaceState extends State<ServerWorkspace>
    with WidgetsBindingObserver {
  SessionServerClient? _client;
  AaServerApi? _api;
  StreamSubscription<void>? _changes;
  Timer? _refreshTimer;
  List<int> _order = defaultDock;
  final _visited = <int>{};
  String? _serviceSession;
  void _changeServiceSession(String? value) {
    if (mounted) {
      setState(() {
        _serviceSession = value;
        _visited.removeWhere(
          (id) =>
              (id == 4 ||
                  id == 5 ||
                  id == 10 ||
                  id == 11 ||
                  id == 12 ||
                  id == 13 ||
                  id == 14 ||
                  id == 17) &&
              id != _tab,
        );
      });
    }
  }

  Future<void> _readDock() async {
    final ids = await widget.settings.loadDock().catchError((_) => defaultDock);
    if (mounted) {
      setState(() {
        _order = ids;
        _visited.retainAll(ids);
        if (!ids.contains(_tab)) _tab = 0;
      });
    }
  }

  int _tab = 0, _generation = 0;
  int? _lessonStart, _group;
  Map<String, dynamic>? _state;
  final Set<String> _selected = {};
  final Map<String, Map<String, dynamic>> _results = {};
  static const _widgetChannel = MethodChannel('antiattendance/launcher_widget');
  bool _widgetScanPending = false;
  bool _loading = true, _refreshing = false, _busy = false;
  String? _error;
  final _scheduleKey = GlobalKey<ServerSchedulePageState>();
  final _passesKey = GlobalKey<ServerPassesPageState>();

  @override
  void initState() {
    super.initState();
    if (!isLite) unawaited(_readDock());
    WidgetsBinding.instance.addObserver(this);
    _changes = ServerSessions.changes.listen((_) {
      if (widget.client == null && ServerSessions.active != _client) {
        if (ServerSessions.active == null) {
          unawaited(QuickPass.clear());
          ++_generation;
          setState(() {
            _serviceSession = null;
            _client = null;
            _api = null;
            _state = null;
            _loading = false;
            _error = null;
          });
        } else {
          _initialize();
        }
      } else if (!_busy) {
        _refreshActive();
      }
    });
    if (!isLite) {
      _widgetChannel.setMethodCallHandler((call) async {
        if (call.method == 'scanAll') {
          _widgetScanPending = true;
          _openWidgetScan();
        }
        if (call.method == 'nfcPasses') _selectTab(2);
      });
      _widgetChannel
          .invokeMethod<bool>('takeScanAllRequest')
          .then((value) {
            if (mounted && value == true) {
              _widgetScanPending = true;
              _openWidgetScan();
            }
          })
          .catchError((Object _) {});
      _widgetChannel
          .invokeMethod<bool>('takeNfcPassRequest')
          .then((value) {
            if (mounted && value == true) _selectTab(2);
          })
          .catchError((Object _) {});
    }
    _initialize();
    _refreshTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!_busy &&
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused) {
        _refreshActive();
      }
    });
  }

  void _refreshActive() {
    if (_tab == 0) _refresh();
    if (_tab == 1) _scheduleKey.currentState?.refresh();
    if (_tab == 2) _passesKey.currentState?.refresh();
  }

  Future<void> _initialize() async {
    final generation = ++_generation;
    try {
      await ServerSessions.initialize();
      if (!mounted || generation != _generation) return;
      final client =
          widget.client ??
          ServerSessions.active ??
          SessionServerClient(defaultSessionServerUrl);
      if (_client != client) _serviceSession = null;
      _client = client;
      _api = AaServerApi(client);
      if (widget.client == null && ServerSessions.active == null) {
        await ServerSessions.connect(client);
      } else {
        await client.fetch();
      }
      if (!mounted || generation != _generation) return;
      if (widget.client == null) {
        client.watch();
        unawaited(SensitiveData.purge().catchError((Object _) {}));
      }
      if (!isLite && widget.client == null) unawaited(QuickPass.sync(_api!));
      await _refresh();
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() {
          _loading = false;
          _error = serverError(context, error);
        });
      }
    }
  }

  Future<void> _refresh({int? lessonStart, bool changeLesson = false}) async {
    if (_refreshing || _api == null || _busy) return;
    setState(() => _refreshing = true);
    final generation = _generation;
    try {
      final state = await _api!.state(
        lessonStart: changeLesson ? lessonStart : _lessonStart,
      );
      if (!mounted || generation != _generation) return;
      final oldLesson = serverObject(
        _state?['selected_lesson'],
      )['lesson_start'];
      final selectedLesson = serverObject(state['selected_lesson']);
      final people = serverRows(state['people']);
      final eligible = people
          .where((p) => p['session'] == 'valid')
          .map((p) => p['id'])
          .whereType<String>()
          .toSet();
      setState(() {
        if (_state == null || oldLesson != selectedLesson['lesson_start']) {
          _selected
            ..clear()
            ..addAll(eligible);
          _results.clear();
        } else {
          _selected.retainAll(eligible);
        }
        if (_group != null &&
            !serverRows(state['groups'])
                .any((group) => group['id'] == _group)) {
          _group = null;
        }
        _state = state;
        _lessonStart = selectedLesson['lesson_start'] as int?;
        _loading = false;
        _error = null;
      });
      _openWidgetScan();
    } catch (error) {
      if (!mounted || generation != _generation) return;
      if (error is SessionServerException &&
          error.status == 409 &&
          _lessonStart != null) {
        _lessonStart = null;
        _selected.clear();
      }
      setState(() {
        _loading = false;
        _error = serverError(context, error);
      });
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  void _openWidgetScan() {
    if (!_widgetScanPending || _state == null || _busy || !mounted) return;
    _widgetScanPending = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_lessonStart == null || _attendanceRecipients.isEmpty) {
        CampusNotice.show(
          context,
          message: tr(
            context,
            'Сейчас нет доступных занятий.',
            'No class available now.',
          ),
        );
        return;
      }
      setState(() => _tab = 0);
      _scan();
    });
  }

  Future<void> _renew() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ServerLoginPage(
          address: AaId.url,
          expectedUserId: AaId.session?.userId,
        ),
      ),
    );
    if (mounted) await _refresh();
  }

  Future<void> _scan() async {
    if (_busy || _api == null || _lessonStart == null) return;
    final lesson = _lessonStart!;
    final people = _attendanceRecipients.toList();
    if (people.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
      _results.removeWhere((id, _) => people.any((p) => p['id'] == id));
    });
    try {
      final results = await Navigator.of(context)
          .push<Map<String, Map<String, dynamic>>>(
            MaterialPageRoute(
              builder: (_) => ServerQrScanner(
                api: _api!,
                people: people,
                lessonStart: lesson,
              ),
            ),
          );
      if (mounted && results != null && lesson == _lessonStart) {
        setState(() => _results.addAll(results));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        await _refresh();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (widget.client == null) {
        _client?.watch();
        if (!isLite && _api != null) unawaited(QuickPass.sync(_api!));
      }
      _refresh();
    }
    if (state == AppLifecycleState.paused && widget.client == null) {
      _client?.pause();
    }
  }

  @override
  void dispose() {
    ++_generation;
    _widgetChannel.setMethodCallHandler(null);
    _changes?.cancel();
    _refreshTimer?.cancel();
    if (widget.client == null) _client?.pause();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _selectTab(int tab) {
    if (_busy || _tab == tab) return;
    setState(() {
      _tab = tab;
      if (tab >= 4) _visited.add(tab);
    });
    if (tab == 0) _refresh();
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => SettingsPage(
          embedded: false,
          serverManaged: true,
          store: widget.settings,
          language: widget.language,
          onLanguageChanged: widget.onLanguageChanged,
          themeMode: widget.themeMode,
          accent: widget.accent,
          onAccentChanged: widget.onAccentChanged,
          onThemeModeChanged: widget.onThemeModeChanged,
          updates: widget.updates,
        ),
      ),
    );
    if (mounted) await _readDock();
  }

  Iterable<Map<String, dynamic>> get _attendanceRecipients =>
      serverRows(_state?['people']).where(
        (person) =>
            _selected.contains(person['id']) &&
            person['session'] == 'valid' &&
            (_group == null || person['group_id'] == _group),
      );

  Widget _attendance() {
    final me = serverObject(_state?['me']);
    final lesson = serverObject(_state?['selected_lesson']);
    final choices = serverRows(_state?['available_lessons']);
    final people = serverRows(_state?['people']);
    final groups = serverRows(_state?['groups']);
    final visible = people
        .where((p) => _group == null || p['group_id'] == _group)
        .toList();
    return Column(
      children: [
        Expanded(
          child: CampusRefresh(
            onRefresh: _refresh,
            child: TopBarScroll(
              builder: (inset) => ListView(
                key: const PageStorageKey('server-attendance'),
                physics: const AlwaysScrollableScrollPhysics(),
                padding: inset + AaPageLayout.insets(context),
                children: [
                  if (_error != null) ServerMessage(message: _error!),
                  if (me['connected'] != true) ...[
                    AaEmptyState(
                      title: tr(
                        context,
                        'Нужен вход в МИРЭА',
                        'MIREA sign-in needed',
                      ),
                      detail: tr(
                        context,
                        'AA ID подключён, но на сервере нет действующей сессии МИРЭА.',
                        'AA ID is signed in, but the server has no connected MIREA session.',
                      ),
                      action: CampusButton.filled(
                        onPressed: _renew,
                        child: Text(
                          tr(context, 'Войти снова', 'Sign in again'),
                        ),
                      ),
                    ),
                  ],
                  if (lesson.isNotEmpty)
                    DashboardCard(
                      radius: AppRadius.xl,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const GlyphIcon(AppGlyphs.clock, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: AaText(
                                  '${lesson['start']}–${lesson['end']}',
                                  role: AaType.monoValue,
                                  color: context.appearance.accentText,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (choices.length > 1)
                            AaPicker(
                              label: tr(context, 'Занятие', 'Class'),
                              options: [
                                for (final choice in choices)
                                  "${choice['start']} · ${choice['subject']}",
                              ],
                              selected: choices.indexWhere(
                                (choice) =>
                                    choice['lesson_start'] == _lessonStart,
                              ),
                              onChanged: _busy || _refreshing
                                  ? null
                                  : (index) => _refresh(
                                      lessonStart:
                                          choices[index]['lesson_start'] as int,
                                      changeLesson: true,
                                    ),
                            )
                          else
                            AaText(
                              '${lesson['subject']}',
                              role: AaType.heading,
                            ),
                          const SizedBox(height: 8),
                          AaText(
                            [lesson['location'], lesson['type']]
                                .whereType<String>()
                                .where((v) => v.trim().isNotEmpty)
                                .join(' · '),
                            color: context.appearance.secondary,
                          ),
                        ],
                      ),
                    )
                  else if (me['connected'] == true)
                    Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: (MediaQuery.sizeOf(context).height * .085)
                            .clamp(28.0, 86.0),
                        horizontal: 12,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          DecoratedBox(
                            decoration: ShapeDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .primaryContainer,
                              shape: AppShape.lg,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: GlyphIcon(
                                AppGlyphs.clock,
                                size: 24,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onPrimaryContainer,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          AaText(
                            tr(
                              context,
                              'Сейчас нет доступных занятий',
                              'No class available now',
                            ),
                            role: AaType.heading,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 6),
                          AaText(
                            tr(
                              context,
                              'Отметка доступна за 30 минут до и после занятия.',
                              'Attendance opens 30 minutes before class and closes 30 minutes after it.',
                            ),
                            color: context.appearance.secondary,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          if (!isLite)
                            CampusButton.action(
                              style: CampusButtonStyle.tonal,
                              onPressed: () => _selectTab(1),
                              label: Text(
                                tr(context, 'Расписание', 'Schedule'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                  if (!isLite)
                    DashboardCard(
                      padding: EdgeInsets.zero,
                      child: CampusListItem(
                        headline: tr(context, 'За день', 'Today'),
                        leading: const GlyphIcon(AppGlyphs.listAdd),
                        showDivider: false,
                        navigation: true,
                        onTap: _api == null
                            ? null
                            : () => Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) => ServerTodayPage(api: _api!),
                                ),
                              ),
                      ),
                    ),
                  if (_state?['schedule_error'] != null)
                    ServerMessage(message: '${_state!['schedule_error']}'),
                  if (visible.isNotEmpty)
                    AaSectionHeading(
                      title:
                          '${tr(context, 'Люди', 'People')} · ${visible.where((p) => _selected.contains(p['id'])).length}/${visible.length}',
                      action: CampusButton.text(
                        onPressed:
                            _busy ||
                                !visible.any((p) => p['session'] == 'valid')
                            ? null
                            : () {
                                final ids = visible
                                    .where((p) => p['session'] == 'valid')
                                    .map((p) => p['id'])
                                    .whereType<String>()
                                    .toSet();
                                setState(() {
                                  if (ids.every(_selected.contains)) {
                                    _selected.removeAll(ids);
                                  } else {
                                    _selected.addAll(ids);
                                  }
                                });
                              },
                        child: Text(
                          visible
                                  .where((p) => p['session'] == 'valid')
                                  .every((p) => _selected.contains(p['id']))
                              ? tr(context, 'Снять выбор', 'Clear selection')
                              : tr(context, 'Выбрать всех', 'Select all'),
                        ),
                      ),
                    ),
                  if (groups.length > 1)
                    AaPicker(
                      label: tr(context, 'Группа', 'Group'),
                      options: [
                        tr(context, 'Все группы', 'All groups'),
                        for (final g in groups) '${g['name']}',
                      ],
                      selected: _group == null
                          ? 0
                          : (groups.indexWhere((g) => g['id'] == _group) + 1)
                                .clamp(0, groups.length),
                      onChanged: _busy
                          ? null
                          : (i) => setState(
                              () => _group = i == 0
                                  ? null
                                  : groups[i - 1]['id'] as int?,
                            ),
                    ),
                  if (groups.length > 1) const SizedBox(height: 8),
                  for (final (index, person) in visible.indexed)
                    DashboardCard(
                      radius: BorderRadius.vertical(
                        top: index == 0
                            ? const Radius.circular(AppCorner.md)
                            : Radius.zero,
                        bottom: index == visible.length - 1
                            ? const Radius.circular(AppCorner.md)
                            : Radius.zero,
                      ),
                      padding: EdgeInsets.zero,
                      child: _person(
                        person,
                        showDivider: index < visible.length - 1,
                      ),
                    ),
                  if (lesson.isNotEmpty &&
                      visible.isEmpty &&
                      _state?['schedule_error'] == null)
                    AaText(
                      tr(
                        context,
                        'Список людей появится для выбранного занятия.',
                        'People appear for the selected class.',
                      ),
                      color: context.appearance.secondary,
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _passesAction() => SizedBox(
    width: double.infinity,
    child: ElasticPress(
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(56),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        ).merge(ElasticPress.buttonStyle),
        onPressed: () => _passesKey.currentState?.openNfc(),
        icon: const GlyphIcon(nfcGlyph, size: 22),
        label: Text(tr(context, 'NFC-пропуска', 'NFC passes')),
      ),
    ),
  );

  Widget _scanAction() {
    final enabled =
        !_busy &&
        !_refreshing &&
        _lessonStart != null &&
        _attendanceRecipients.isNotEmpty;
    return SizedBox(
      width: double.infinity,
      child: ElasticPress(
        enabled: enabled,
        child: FilledButton.icon(
          onPressed: enabled ? _scan : null,
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 56),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          ).merge(ElasticPress.buttonStyle),
          icon: const GlyphIcon(AppGlyphs.qrCode, size: 22),
          label: Text(
            tr(context, 'Сканировать QR-код', 'Scan QR code'),
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }

  Widget _person(Map<String, dynamic> person, {required bool showDivider}) {
    final id = person['id'] as String;
    final result = _results[id] ?? serverObject(person['mark']);
    final valid = person['session'] == 'valid';
    return CampusListItem(
      showDivider: showDivider,
      leading: CampusCheckbox(
        value: _selected.contains(id),
        onChanged: _busy || !valid
            ? null
            : (_) => setState(() {
                if (!_selected.add(id)) _selected.remove(id);
              }),
      ),
      onTap: _busy || !valid
          ? null
          : () => setState(() {
              if (!_selected.add(id)) _selected.remove(id);
            }),
      headline: '${person['label'] ?? person['username'] ?? '—'}',
      supportingText: [
        if (person['group_name'] != null) '${person['group_name']}',
        if (!valid) tr(context, 'Нужен повторный вход', 'Sign-in needed'),
        if (person['inside'] == true)
          tr(context, 'В университете', 'On campus'),
        if (person['inside'] == false)
          tr(context, 'Вне университета', 'Off campus'),
        if (result.isNotEmpty)
          trMessage(context, '${result['message'] ?? result['state']}'),
      ].join(' · '),
    );
  }

  Widget _unavailable() => TopBarScroll(
    builder: (inset) => ListView(
      padding: inset + AaPageLayout.insets(context),
      children: [
        AaEmptyState(
          title: tr(context, 'Сервер недоступен', 'Server unavailable'),
          detail: _error ?? '',
          action: CampusButton.filled(
            onPressed: _initialize,
            child: Text(tr(context, 'Повторить', 'Retry')),
          ),
        ),
        if (!isLite)
          CampusButton.text(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(builder: (_) => const SessionServerPage()),
            ),
            child: Text(tr(context, 'Адрес сервера', 'Server address')),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final api = _api;
    final unavailable = _loading
        ? const Center(child: CampusProgress.compact())
        : _unavailable();
    if (isLite) {
      return CampusScaffold(
        scrollBehind: true,
        appBar: CampusAppBar(
          title: const Text('AA Lite'),
          actions: [
            IconButton(
              tooltip: tr(context, 'О приложении', 'About'),
              icon: const Icon(Icons.info_outline_rounded),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => const AboutPage()),
              ),
            ),
            IconButton(
              tooltip: tr(context, 'Выйти', 'Sign out'),
              icon: const Icon(Icons.logout_rounded),
              onPressed: _busy
                  ? null
                  : () async {
                      final yes = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: Text(
                            tr(ctx, 'Выйти из AA ID', 'Sign out of AA ID'),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: Text(tr(ctx, 'Отмена', 'Cancel')),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: Text(tr(ctx, 'Выйти', 'Sign out')),
                            ),
                          ],
                        ),
                      );
                      if (yes == true && mounted) await AaId.signOut();
                    },
            ),
          ],
        ),
        body: _state == null ? unavailable : _attendance(),
        bottomNavigationBar: _state == null
            ? null
            : SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                  child: _scanAction(),
                ),
              ),
      );
    }
    return PopScope(
      canPop: _order.contains(_tab),
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !_order.contains(_tab)) _selectTab(3);
      },
      child: ScreenNavigation(
        order: _order,
        selectedIndex: _tab,
        onSelected: _selectTab,
        onOpenSettings: _openSettings,
        onDeveloper: () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => DebugMenuPage(
              activities: [
                if (api != null) ...[
                  (tr(context, 'За день', 'Today'), ServerTodayPage(api: api)),
                  (
                    tr(context, 'Быстрый проход', 'Quick scan'),
                    QuickPassPage(api: api),
                  ),
                ],
              ],
              updates: widget.updates,
              loadReport: (context) async {
                final report = await DebugReportCollector().collect(
                  accounts: const [],
                  selected: const {},
                  settings: widget.settings,
                  updates: widget.updates,
                  appState: {
                    'active_tab': _tab,
                    'refreshing': _refreshing,
                    'server_connected': _api != null,
                  },
                  display: {
                    'refresh_rate_hz': View.of(context).display.refreshRate,
                    'size': MediaQuery.sizeOf(context).toString(),
                    'scale': MediaQuery.textScalerOf(context).scale(1),
                  },
                );
                final people = serverRows(_state?['people']);
                report['Accounts & sessions'] = {
                  'visible': people.length,
                  'selected': _selected.length,
                  'expired': people
                      .where((p) => p['session'] == 'expired')
                      .length,
                };
                return report;
              },
            ),
          ),
        ),
        bottomAction: switch (_tab) {
          0 when _state != null => _scanAction(),
          2 when api != null => _passesAction(),
          _ => null,
        },
        child: IndexedStack(
          index: _tab,
          children: [
            _state == null ? unavailable : _attendance(),
            if (api == null)
              unavailable
            else
              SafeArea(
                bottom: false,
                child: ServerSchedulePage(
                  key: _scheduleKey,
                  openChanges: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => ScheduleChangesPage(
                        server: api.client,
                        session: _serviceSession,
                        onSession: _changeServiceSession,
                      ),
                    ),
                  ),
                  api: api,
                  active: _tab == 1,
                ),
              ),
            if (api == null)
              unavailable
            else
              ServerPassesPage(key: _passesKey, api: api, active: _tab == 2),
            CampusServicesPage(
              session: _serviceSession,
              onSession: _changeServiceSession,
              openSchedule: _order.contains(1) ? null : () => _selectTab(1),
              openPasses: _order.contains(2) ? null : () => _selectTab(2),
              server: api,
              openToday: api == null
                  ? null
                  : () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => ServerTodayPage(api: api),
                      ),
                    ),
            ),
            for (int id = 4; id < dockIcons.length; id++)
              if (!_visited.contains(id))
                const SizedBox.shrink()
              else
                TickerMode(
                  key: ValueKey((id, api)),
                  enabled: _tab == id,
                  child: switch (id) {
                    4 || 12 => AcademicPage(
                      attendance: id == 12,
                      server: api?.client,
                      session: _serviceSession,
                      onSession: _changeServiceSession,
                    ),
                    5 => EquipmentPage(
                      server: api?.client,
                      session: _serviceSession,
                      onSession: _changeServiceSession,
                    ),
                    6 => api == null ? unavailable : ServerTodayPage(api: api),
                    7 => ScheduleComparePage(server: api),
                    8 => const CampusMapsPage(),
                    17 => SemesterCourseworkPage(
                      server: api?.client,
                      session: _serviceSession,
                      onSession: _changeServiceSession,
                    ),
                    15 || 16 => UniversityDirectoryPage(handbook: id == 16),
                    14 => ScheduleChangesPage(
                      server: api?.client,
                      session: _serviceSession,
                      onSession: _changeServiceSession,
                    ),
                    13 => StudyLanguagePage(
                      server: api?.client,
                      session: _serviceSession,
                      onSession: _changeServiceSession,
                    ),
                    10 || 11 => PulseInboxPage(
                      forms: id == 11,
                      server: api?.client,
                      session: _serviceSession,
                      onSession: _changeServiceSession,
                    ),
                    _ =>
                      api == null
                          ? unavailable
                          : ServerProfilePage(api: api, active: _tab == id),
                  },
                ),
          ],
        ),
      ),
    );
  }
}

String serverError(BuildContext context, Object error) {
  final status = error is SessionServerException ? error.status : null;
  return switch (status) {
    401 => tr(context, 'Войдите в AA ID снова.', 'Sign in to AA ID again.'),
    403 => tr(
      context,
      'Сервер не разрешил это действие.',
      'The server did not allow this action.',
    ),
    404 => tr(
      context,
      'Запись не найдена или недоступна.',
      'This record is unavailable.',
    ),
    409 => tr(
      context,
      'Данные изменились. Обновите список и повторите действие.',
      'The context changed. Refresh and choose again.',
    ),
    429 => tr(
      context,
      'Слишком много запросов. Подождите немного.',
      'Too many requests. Please wait.',
    ),
    _ => tr(
      context,
      'Не удалось получить ответ. Проверьте подключение.',
      'Could not get a response. Check your connection.',
    ),
  };
}

class ServerMessage extends StatelessWidget {
  const ServerMessage({super.key, required this.message, this.isError = true});
  final String message;
  final bool isError;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Semantics(
      liveRegion: true,
      child: AaText(
        message,
        color: isError
            ? Theme.of(context).colorScheme.error
            : context.appearance.secondary,
      ),
    ),
  );
}
