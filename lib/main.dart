import 'edition.dart';

import 'package:antiattendance/frontend/typography.dart';

import 'aa_id_page.dart';
import 'server_workspace.dart';
import 'frontend/attendance_page.dart';
import 'debug_menu_page.dart';
import 'server_sessions.dart';
import 'session_server_sync.dart';
import 'sensitive_data.dart';
import 'session_server_page.dart';
import 'updates_page.dart';
import 'campus_design.dart';
import 'screen_navigation.dart';
import 'theme_crossfade.dart';
import 'app_haptics.dart';
import 'server_login_page.dart';
import 'aa_id.dart';
import 'expressive.dart';

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'accounts.dart';
import 'session_check.dart';
import 'session_recovery_page.dart';
import 'app_settings.dart';
import 'app_theme.dart';
import 'attendance_log.dart';
import 'group_picker_page.dart';
import 'l10n.dart';
import 'nearby_receive_page.dart';
import 'nearby_share_page.dart';
import 'nfc_pass.dart';
import 'nfc_pass_page.dart';
import 'pulse_api.dart';
import 'pulse_login.dart';
import 'batch_login_page.dart';
import 'queue_scan_page.dart';
import 'schedule_api.dart';
import 'schedule_page.dart';
import 'session_import_page.dart';
import 'session_share_page.dart';
import 'settings_page.dart';
import 'update_service.dart';
import 'study_summary.dart';
import 'study_summary_page.dart';
import 'alert_sync.dart';
import 'alert_coordinator.dart';

@pragma('vm:entry-point')
Future<void> appAlertsBackground() => runAppAlertsBackground();

@pragma('vm:entry-point')
Future<void> studySummaryBackground() => runStudySummaryBackground();

void main() {
  WidgetsFlutterBinding.ensureInitialized().deferFirstFrame();
  runApp(const AntiattendanceApp(holdFirstFrame: true));
}

class AntiattendanceApp extends StatefulWidget {
  const AntiattendanceApp({super.key, this.holdFirstFrame = false});

  final bool holdFirstFrame;

  @override
  State<AntiattendanceApp> createState() => _AntiattendanceAppState();
}

class _AntiattendanceAppState extends State<AntiattendanceApp>
    with WidgetsBindingObserver {
  static const _updatesChannel = MethodChannel('antiattendance/updates');
  final _navigatorKey = GlobalKey<NavigatorState>();
  Timer? _updateTimer;
  bool _updatesPageOpen = false;
  final AppSettingsStore _settingsStore = AppSettingsStore();
  final UpdateController _updates = UpdateController();
  String? _language;
  late final _alerts = AppAlertCoordinator(language: () => _language ?? 'en');
  AppThemeMode _themeMode = AppThemeMode.light;
  AppAccent _accent = AppAccent.teal;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (isLite) {
      unawaited(_initialize());
      return;
    }
    _updates.addListener(_notifyUpdate);
    DebugFrameMonitor.start();
    if (Platform.isAndroid) _alerts.start();
    if (Platform.isAndroid) {
      studySummaryChannel.setMethodCallHandler((call) async {
        if (call.method == 'openSummary') {
          await _navigatorKey.currentState?.push<void>(
            MaterialPageRoute(builder: (_) => const StudySummaryPage()),
          );
        }
      });
      _updatesChannel.setMethodCallHandler((call) async {
        if (call.method == 'openUpdates') await _openUpdates();
      });
    }
    unawaited(_initialize());
    _updateTimer = Timer.periodic(
      const Duration(hours: 6),
      (_) => unawaited(_updates.check(force: false)),
    );
  }

  Future<void> _initialize() async {
    try {
      await Future.wait([
        _loadLanguage(),
        _loadAppearance(),
        _loadAccent(),
        _loadFeedback(),
      ]);
      if (isLite) return;
      unawaited(_updates.check(force: false));
      if (Platform.isAndroid) {
        try {
          await _updatesChannel.invokeMethod<void>('configure', {
            'language': _language,
          });
          final openSummary =
              await studySummaryChannel.invokeMethod<bool>('takeOpenRequest') ??
              false;
          if (openSummary) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _navigatorKey.currentState?.push<void>(
                MaterialPageRoute(builder: (_) => const StudySummaryPage()),
              );
            });
          }
          final open =
              await _updatesChannel.invokeMethod<bool>('takeOpenRequest') ??
              false;
          if (open && mounted) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) unawaited(_openUpdates());
            });
          }
        } catch (_) {
          /* Updates remain accessible when notifications are unavailable. */
        }
      }
    } finally {
      if (widget.holdFirstFrame) {
        WidgetsBinding.instance.allowFirstFrame();
      }
    }
  }

  @override
  void dispose() {
    _alerts.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _updateTimer?.cancel();
    if (Platform.isAndroid) _updatesChannel.setMethodCallHandler(null);
    _updates.removeListener(_notifyUpdate);
    _updates.dispose();
    DebugFrameMonitor.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!isLite && Platform.isAndroid) {
      _alerts.resume(state == AppLifecycleState.resumed);
    }
    if (state == AppLifecycleState.resumed) {
      unawaited(_loadAppearance());
      if (!isLite) unawaited(_updates.check(force: false));
      final server = ServerSessions.active;
      if (server != null) {
        server.watch();
        SessionAutoSync.request();
      }
    } else if (state == AppLifecycleState.paused) {
      ServerSessions.active?.pause();
    }
  }

  void _notifyUpdate() {
    if (!Platform.isAndroid || _updates.checking || !_updates.updateAvailable) {
      return;
    }
    unawaited(
      _updatesChannel
          .invokeMethod<void>('notify', {'tag': _updates.release!.tag})
          .catchError((Object _) {}),
    );
  }

  Future<void> _openUpdates() async {
    if (!mounted || _updatesPageOpen) return;
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    _updatesPageOpen = true;
    try {
      if (Platform.isAndroid) {
        try {
          await nfcPassChannel.invokeMethod<void>('stop');
        } catch (_) {}
      }
      if (mounted) {
        await navigator.push<void>(
          MaterialPageRoute(builder: (_) => UpdatesPage(updates: _updates)),
        );
      }
    } finally {
      _updatesPageOpen = false;
    }
  }

  Future<void> _loadLanguage() async {
    try {
      final language = await _settingsStore.loadLanguage();
      if (mounted) setState(() => _language = language);
      unawaited(_syncWidgetLanguage(language));
    } catch (_) {
      // A fresh install uses the phone language if settings are unavailable.
    }
  }

  Future<void> _syncWidgetLanguage(String? language) async {
    if (!Platform.isAndroid) return;
    try {
      await _updatesChannel.invokeMethod<void>('configure', {
        'language': language,
      });
      await const MethodChannel('antiattendance/launcher_widget')
          .invokeMethod<void>('setWidgetLanguage', {'language': language});
    } catch (_) {}
  }

  Future<void> _loadFeedback() async {
    var enabled = true;
    try {
      enabled = await _settingsStore.interfaceSounds();
    } catch (_) {}
    AppHaptics.soundsEnabled = enabled;
  }

  Future<void> _loadAccent() async {
    try {
      final accent = await _settingsStore.loadAccent();
      if (mounted) setState(() => _accent = accent);
    } catch (_) {
      // Keep the default accent if storage is unavailable.
    }
  }

  Future<void> _loadAppearance() async {
    var mode = AppThemeMode.light;
    try {
      mode = await _settingsStore.loadThemeMode();
    } catch (_) {
      // Saved appearance is optional at startup.
    }
    if (mounted) setState(() => _themeMode = mode);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: isLite ? 'AA Lite' : 'AntiAttendance',
    navigatorKey: _navigatorKey,
    debugShowCheckedModeBanner: false,
    themeAnimationDuration: Duration.zero,
    theme: AppTheme.build(_themeMode, accent: _accent),
    builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: _themeMode == AppThemeMode.light
            ? Brightness.dark
            : Brightness.light,
        statusBarBrightness: _themeMode == AppThemeMode.light
            ? Brightness.light
            : Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
        systemNavigationBarIconBrightness: _themeMode == AppThemeMode.light
            ? Brightness.dark
            : Brightness.light,
      ),
      // The scanner and QR plugins still import the SDK Material library.
      // ignore: deprecated_member_use
      child: MaterialUiCompatibilityBridge(
        child: ThemeCrossfade(mode: _themeMode, child: child!),
      ),
    ),
    locale: _language == null ? null : Locale(_language!),
    supportedLocales: const [
      Locale('en'),
      Locale('ru'),
      Locale('fr'),
      Locale('pt'),
      Locale('zh'),
    ],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: AaIdGate(
      tutorialStore: isLite ? null : _settingsStore,
      language: _language,
      themeMode: _themeMode,
      onLanguageChanged: (value) {
        setState(() => _language = value);
        unawaited(_syncWidgetLanguage(value));
      },
      onThemeModeChanged: (value) => setState(() => _themeMode = value),
      child: ServerWorkspace(
        settings: _settingsStore,
        language: _language,
        onLanguageChanged: (language) {
          setState(() => _language = language);
          unawaited(_syncWidgetLanguage(language));
          final service = StudySummaryService();
          unawaited(
            service
                .sync()
                .catchError((Object _) {})
                .whenComplete(service.close),
          );
        },
        themeMode: _themeMode,
        accent: _accent,
        onAccentChanged: (accent) => setState(() => _accent = accent),
        onThemeModeChanged: (mode) => setState(() => _themeMode = mode),
        updates: _updates,
      ),
    ),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    this.store,
    this.api,
    this.scanQr,
    this.scheduleApi,
    this.logStore,
    this.settingsStore,
    this.language,
    this.onLanguageChanged,
    this.themeMode = AppThemeMode.light,
    this.onThemeModeChanged,
    this.updates,
    this.sessionChecker = checkSession,
    this.useAdaptiveNavigation = false,
    this.legacyMode = false,
  });

  final bool useAdaptiveNavigation;
  final bool legacyMode;
  final Future<SessionCheckResult> Function(SavedAccount) sessionChecker;
  final AccountStore? store;
  final PulseApi? api;
  final ScheduleApi? scheduleApi;
  final AttendanceLogStore? logStore;
  final AppSettingsStore? settingsStore;
  final String? language;
  final ValueChanged<String?>? onLanguageChanged;
  final AppThemeMode themeMode;
  final ValueChanged<AppThemeMode>? onThemeModeChanged;
  final UpdateController? updates;
  final Future<String?> Function(BuildContext context)? scanQr;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const _widgetChannel = MethodChannel('antiattendance/launcher_widget');
  late final AccountStore _store = widget.store ?? AccountStore();
  late final PulseApi _api = widget.api ?? PulseApi();
  late final ScheduleApi _scheduleApi = widget.scheduleApi ?? ScheduleApi();
  late final AttendanceLogStore _logStore =
      widget.logStore ?? AttendanceLogStore();
  late final AppSettingsStore _settingsStore =
      widget.settingsStore ?? AppSettingsStore();
  int? _attendanceGroupId;
  bool _matchesAttendanceGroup(SavedAccount a) =>
      _attendanceGroupId == null ||
      (_attendanceGroupId == 0
          ? a.groupId == null
          : a.groupId == _attendanceGroupId);
  int _tab = 0;

  void _selectScreen(int index) => _changeTab(index);

  bool _scheduleVisited = false;
  bool _settingsVisited = false;
  var _nfcPageKey = GlobalKey<NfcPassPageState>();
  StreamSubscription<void>? _serverUpdates;

  void _changeTab(int index) {
    if (index == _tab) return;
    if (_tab == 3) {
      unawaited(_load(preserveSelection: true));
      _scheduleSummarySync();
    }
    if (index == 1) _scheduleVisited = true;
    if (index == 3) _settingsVisited = true;
    if (_tab == 2 && index != 2) {
      unawaited(
        _nfcPageKey.currentState?.deactivateQueue() ?? Future<void>.value(),
      );
    }
    if (index != 2) _nfcStartOnOpen = false;
    if (_tab != 2 && index == 2) _nfcPageKey = GlobalKey<NfcPassPageState>();
    setState(() => _tab = index);
  }

  DateTime? _scheduleDay;
  int? _scheduleGroupId;
  final _selected = <String>{};
  final _results = <String, ApprovalResult>{};
  final _errors = <String, String>{};
  final _sessionChecks = <String, String>{};
  final _checkingSessions = <String>{};
  List<SavedAccount> _accounts = [];
  List<AttendanceMark>? _marks;
  bool _loading = true;
  bool _loadError = false;
  bool _scanning = false;
  bool _submitting = false;
  bool _widgetScanPending = false;
  bool _nfcWidgetPending = false;
  bool _nfcStartOnOpen = false;
  bool _widgetScanScheduled = false;
  Timer? _counterRefreshTimer;
  Timer? _sessionRefreshTimer;

  Timer? _summarySyncTimer;
  void _scheduleSummarySync() {
    _summarySyncTimer?.cancel();
    _summarySyncTimer = Timer(const Duration(seconds: 2), () async {
      if (!Platform.isAndroid) return;
      final service = StudySummaryService(
        api: _scheduleApi,
        accounts: _store,
        log: _logStore,
        settings: _settingsStore,
      );
      try {
        await service.sync();
      } catch (_) {
        /* Existing cached schedules remain armed if offline. */
      }
    });
  }

  bool get _busy => _scanning || _submitting;

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) {
      _widgetChannel.setMethodCallHandler(_onWidgetCall);
      unawaited(_takeInitialWidgetRequest());
    }
    SessionAutoSync.install();
    unawaited(SensitiveData.purge().catchError((Object _) {}));
    _serverUpdates = ServerSessions.changes.listen((_) async {
      if (_busy || !mounted) return;
      await _nfcPageKey.currentState?.deactivateQueue();
      if (!mounted) return;
      setState(() => _nfcPageKey = GlobalKey<NfcPassPageState>());
      await _load(preserveSelection: true);
    });
    _scheduleCounterRefresh();
    _sessionRefreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        setState(() {});
        SessionAutoSync.request();
      }
    });
    _load();
  }

  void _scheduleCounterRefresh() {
    final now = DateTime.now();
    final nextDay = DateTime(now.year, now.month, now.day + 1);
    _counterRefreshTimer = Timer(nextDay.difference(now), () {
      if (!mounted) return;
      setState(() {});
      _scheduleCounterRefresh();
    });
  }

  Future<void> _onWidgetCall(MethodCall call) async {
    if (call.method == 'scanAll') _requestWidgetScan();
    if (call.method == 'nfcPasses') {
      _nfcWidgetPending = true;
      _openPendingWidgetNfc();
    }
  }

  Future<void> _takeInitialWidgetRequest() async {
    try {
      if (await _widgetChannel.invokeMethod<bool>('takeScanAllRequest') ==
          true) {
        _requestWidgetScan();
      }
      if (await _widgetChannel.invokeMethod<bool>('takeNfcPassRequest') ==
          true) {
        _nfcWidgetPending = true;
        _openPendingWidgetNfc();
      }
    } catch (_) {
      // Normal app launches continue if the native widget bridge is unavailable.
    }
  }

  void _openPendingWidgetNfc() {
    if (!_nfcWidgetPending || _loading || _loadError || _busy || !mounted) {
      return;
    }
    _nfcWidgetPending = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
      if (_tab == 2 && _nfcPageKey.currentState != null) {
        unawaited(_nfcPageKey.currentState!.startFromWidget());
      } else {
        _nfcStartOnOpen = true;
        _changeTab(2);
      }
    });
  }

  void _requestWidgetScan() {
    if (!mounted) return;
    _widgetScanPending = true;
    _openPendingWidgetScan();
  }

  void _openPendingWidgetScan() {
    if (!_widgetScanPending ||
        _widgetScanScheduled ||
        _loading ||
        _loadError ||
        _busy ||
        !mounted) {
      return;
    }
    _widgetScanScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _widgetScanScheduled = false;
      if (!_widgetScanPending || _loading || _loadError || _busy || !mounted) {
        return;
      }
      _widgetScanPending = false;
      if (_accounts.isEmpty) {
        _message(
          tr(context, 'Сначала добавьте аккаунты.', 'Add accounts first.'),
        );
        return;
      }
      _changeTab(0);
      unawaited(
        _scanQueue(
          overrideAccounts: _accounts.where(_matchesAttendanceGroup).toList(),
        ),
      );
    });
  }

  @override
  void dispose() {
    if (Platform.isAndroid) _widgetChannel.setMethodCallHandler(null);
    _serverUpdates?.cancel();
    _counterRefreshTimer?.cancel();
    _sessionRefreshTimer?.cancel();
    _summarySyncTimer?.cancel();
    if (widget.api == null) _api.close();
    if (widget.scheduleApi == null) _scheduleApi.close();
    super.dispose();
  }

  Future<void> _load({bool preserveSelection = false}) async {
    final background = preserveSelection && !_loading && !_loadError;
    if (!background && !_loading && mounted) setState(() => _loading = true);
    try {
      final accounts = await _store.load();
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        if (_attendanceGroupId != null &&
            !accounts.any(_matchesAttendanceGroup)) {
          _attendanceGroupId = null;
        }
        if (!background || accounts.isEmpty) {
          _marks = accounts.isEmpty ? [] : null;
        }
        if (preserveSelection) {
          final mappings =
              ServerSessions.active?.importedIds ?? const <String, String>{};
          final migrated = [
            for (final id in _selected)
              if (mappings[id] != null) 'server_${mappings[id]}',
          ];
          _selected.addAll(migrated);
          _selected.retainAll(accounts.map((account) => account.id));
        } else {
          _selected.clear();
          _selected.addAll(accounts.map((account) => account.id));
        }
        _selected.retainAll(
          accounts.where(_matchesAttendanceGroup).map((a) => a.id),
        );
        _loading = false;
        _loadError = false;
      });
      ServerSessions.active?.watch();
      if (accounts.isNotEmpty) unawaited(_refreshMarks());
      _openPendingWidgetScan();
      _openPendingWidgetNfc();
    } catch (_) {
      if (background) return;
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = true;
        });
      }
    }
  }

  Future<void> _refreshMarks() async {
    try {
      final marks = await _logStore.load();
      if (mounted) setState(() => _marks = marks);
      _scheduleSummarySync();
    } catch (_) {
      if (mounted) setState(() => _marks = null);
    }
  }

  void _message(String message) {
    CampusNotice.show(context, message: trMessage(context, message));
  }

  bool _debugVisible = false;

  void _revealDebug() {
    setState(() => _debugVisible = true);
    _selectScreen(4);
  }

  Future<Map<String, Object?>> _loadDebugReport(BuildContext debugContext) {
    final collector = DebugReportCollector();
    final media = MediaQuery.of(debugContext);
    final theme = Theme.of(debugContext);
    String hex(Color color) =>
        '#${color.toARGB32().toRadixString(16).padLeft(8, '0')}';
    return collector.collect(
      accounts: List.of(_accounts),
      selected: Set.of(_selected),
      settings: _settingsStore,
      updates: widget.updates,
      appState: {
        'active_tab': [
          'attendance',
          'schedule',
          'passes',
          'settings',
          'developer',
        ][_tab],
        'accounts_loading': _loading,
        'accounts_load_failed': _loadError,
        'scanning': _scanning,
        'submitting': _submitting,
        'attendance_log_loaded': _marks != null,
        'attendance_records': _marks?.length,
        'approval_results': {
          for (final state in ApprovalState.values)
            state.name: _results.values.where((r) => r.state == state).length,
        },
        'attendance_errors': _errors.length,
        'session_checks_in_progress': _checkingSessions.length,
        'completed_session_checks': _sessionChecks.length,
        'schedule_visited': _scheduleVisited,
        'schedule_day': _scheduleDay?.toIso8601String(),
        'schedule_group_assigned': _scheduleGroupId != null,
        'pending_scan_widget_request': _widgetScanPending,
        'pending_nfc_widget_request': _nfcWidgetPending,
        'appearance': widget.themeMode.name,
        'brightness': theme.brightness.name,
        'accent_argb': hex(theme.colorScheme.primary),
        'surface_argb': hex(theme.colorScheme.surface),
        'language_preference': widget.language ?? 'system',
        'resolved_locale': Localizations.localeOf(debugContext).toLanguageTag(),
        'lifecycle': WidgetsBinding.instance.lifecycleState?.name,
      },
      display: {
        'refresh_rate_hz': View.of(debugContext).display.refreshRate,
        'logical_width': media.size.width,
        'logical_height': media.size.height,
        'pixel_ratio': media.devicePixelRatio,
        'text_scale_at_16': media.textScaler.scale(16) / 16,
        'padding_top': media.padding.top,
        'padding_bottom': media.padding.bottom,
        'keyboard_inset': media.viewInsets.bottom,
        'disable_animations': media.disableAnimations,
        'accessible_navigation': media.accessibleNavigation,
        'bold_text': media.boldText,
        'high_contrast': media.highContrast,
        'platform_brightness': media.platformBrightness.name,
      },
    );
  }

  Future<void> _openSettings() async {
    if (widget.useAdaptiveNavigation) {
      _selectScreen(3);
      return;
    }
    await _nfcPageKey.currentState?.deactivateQueue();
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => SettingsPage(
          store: _settingsStore,
          accounts: _accounts,
          scheduleApi: _scheduleApi,
          language: widget.language,
          onLanguageChanged: widget.onLanguageChanged ?? (_) {},
          themeMode: widget.themeMode,
          onThemeModeChanged: widget.onThemeModeChanged ?? (_) {},
          updates: widget.updates,
        ),
      ),
    );
    if (mounted) await _load(preserveSelection: true);
    _scheduleSummarySync();
  }

  Future<void> _openServerLogin() async {
    await _nfcPageKey.currentState?.deactivateQueue();
    if (!mounted) return;
    await ServerSessions.initialize();
    final server = ServerSessions.active;
    if (!mounted) return;
    if (server == null) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => const SessionServerPage()),
      );
    } else {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => ServerLoginPage(
            address: server.base.toString(),
            expectedUserId: AaId.session?.userId,
          ),
        ),
      );
    }
    if (mounted) await _load(preserveSelection: true);
  }

  Future<String?> _askText({
    required String title,
    required String hint,
    required String action,
    String? initial,
    int? maxLength,
  }) => showExpressiveDialog<String>(
    context: context,
    builder: (_) => _TextInputDialog(
      title: title,
      hint: hint,
      action: action,
      initial: initial,
      maxLength: maxLength,
    ),
  );

  Future<void> _manageServerAccounts() async {
    await _nfcPageKey.currentState?.deactivateQueue();
    if (!mounted) return;
    _message(
      tr(
        context,
        'Управляйте общими аккаунтами в панели сервера.',
        'Manage shared accounts in the server panel.',
      ),
    );
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const SessionServerPage()));
  }

  Future<void> _recoverSessions() async {
    if (_busy) return;
    if (!widget.legacyMode) {
      await _openServerLogin();
      return;
    }
    final accounts = _accounts.where((a) => _selected.contains(a.id)).toList();
    if (accounts.isEmpty) return;
    if (accounts.any((a) => serverAccountId(a.cookie) != null)) {
      await _manageServerAccounts();
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => SessionRecoveryPage(
          accounts: accounts,
          checker: widget.sessionChecker,
          onExpired: _markSessionExpired,
          onSave: (old, next) async {
            if (!_accounts.any(
              (a) => a.id == old.id && a.cookie == old.cookie,
            )) {
              throw StateError('Account changed during recovery');
            }
            if (_accounts.any(
              (a) => a.id != old.id && a.cookie == next.cookie,
            )) {
              throw StateError('Account already saved');
            }
            final updated = _accounts
                .map((a) => a.id == old.id ? next : a)
                .toList();
            await _store.save(updated);
            _scheduleSummarySync();
            if (mounted) {
              setState(() {
                _accounts = updated;
                _errors.remove(old.id);
                _results.remove(old.id);
                _sessionChecks.remove(old.id);
              });
            }
          },
        ),
      ),
    );
  }

  Future<void> _addAccounts() async {
    if (!widget.legacyMode) {
      await _openServerLogin();
      return;
    }
    final batch = await showChoicePage<bool>(
      context,
      title: tr(context, 'Добавить аккаунты', 'Add accounts'),
      options: [
        ChoiceOption(
          value: false,
          label: tr(context, 'Один пользователь', 'Single user'),
        ),
        ChoiceOption(
          value: true,
          label: tr(context, 'Несколько пользователей', 'Multiple users'),
          supporting: tr(
            context,
            'До 10 QR-кодов одновременно',
            'Up to 10 QR codes at once',
          ),
        ),
      ],
    );
    if (!mounted || batch == null) return;
    if (!batch) {
      await _login();
      return;
    }
    if (!await BatchLoginPage.supported()) {
      if (mounted) {
        _message(
          tr(
            context,
            'Для группового входа нужен Android с обновлённым System WebView. Используйте одиночный вход.',
            'Batch sign-in needs Android with an updated System WebView. Use single sign-in on this device.',
          ),
        );
      }
      return;
    }
    if (!mounted) return;
    var count = 3;
    final chosen = await showExpressiveDialog<int>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          scrollable: true,
          title: AaText(
            tr(
              context,
              'Сколько пользователей?',
              'How many users?',
            ).toLowerCase(),
            role: AaType.heading,
            weight: 400,
          ),
          content: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CampusTextAction(
                onPressed: count > 1 ? () => update(() => count--) : null,
                label: '−',
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: AaText('$count', role: AaType.display, weight: 400),
                  ),
                ),
              ),
              CampusTextAction(
                onPressed: count < 10 ? () => update(() => count++) : null,
                label: '+',
              ),
            ],
          ),
          actions: [
            CampusButton.text(
              onPressed: () => Navigator.pop(context),
              child: Text(tr(context, 'Отмена', 'Cancel')),
            ),
            CampusButton.text(
              onPressed: () => Navigator.pop(context, count),
              child: Text(tr(context, 'Продолжить', 'Continue')),
            ),
          ],
        ),
      ),
    );
    if (!mounted || chosen == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BatchLoginPage(
          count: chosen,
          onSave: (account) async {
            final current = await _store.load();
            if (current.any((item) => item.cookie == account.cookie)) {
              throw StateError('Already enrolled');
            }
            final next = [...current, account];
            await _store.save(next);
            if (mounted) {
              setState(() {
                _accounts = next;
                _selected.add(account.id);
              });
            }
            _scheduleSummarySync();
          },
        ),
      ),
    );
  }

  Future<void> _login({SavedAccount? replace}) async {
    if (_busy) return;
    if (!widget.legacyMode) {
      await _openServerLogin();
      return;
    }
    if (replace != null && serverAccountId(replace.cookie) != null) {
      await _manageServerAccounts();
      return;
    }
    if (!Platform.isAndroid && !Platform.isIOS) {
      _message(
        tr(
          context,
          'Вход через МИРЭА доступен на Android и iOS.',
          'MIREA sign-in is available on Android and iOS.',
        ),
      );
      return;
    }
    final session = await Navigator.of(context).push<SavedAccount>(
      MaterialPageRoute(
        builder: (_) => PulseLoginPage(accountLabel: replace?.label),
      ),
    );
    if (!mounted || session == null) return;
    final cookie = session.cookie;
    final label =
        replace?.label ??
        await _askText(
          title: tr(context, 'Имя аккаунта', 'Account name'),
          hint: tr(
            context,
            'Например, имя друга',
            'For example, a friend’s name',
          ),
          action: tr(context, 'Сохранить', 'Save'),
          initial: replace?.label,
          maxLength: 60,
        );
    if (!mounted || label == null) return;
    if (_accounts.any(
      (item) => item.id != replace?.id && item.cookie == cookie,
    )) {
      _message(
        tr(
          context,
          'Этот аккаунт уже добавлен.',
          'This account is already added.',
        ),
      );
      return;
    }
    final id = replace?.id ?? DateTime.now().microsecondsSinceEpoch.toString();
    final next = [
      ..._accounts.where((item) => item.id != id),
      SavedAccount(
        id: id,
        label: label,
        cookie: cookie,
        expiresAt: session.expiresAt,
        groupId: replace?.groupId,
        groupName: replace?.groupName,
      ),
    ];
    try {
      await _store.save(next);
      _scheduleSummarySync();
      if (mounted) {
        setState(() {
          _accounts = next;
          _selected.add(id);
          _results.remove(id);
          _errors.remove(id);
          _sessionChecks.remove(id);
        });
      }
    } catch (_) {
      if (mounted) {
        _message(
          tr(
            context,
            'Не удалось сохранить аккаунт.',
            'Could not save the account.',
          ),
        );
      }
    }
  }

  Future<void> _rename(SavedAccount account) async {
    if (_busy) return;
    if (serverAccountId(account.cookie) != null) {
      await _manageServerAccounts();
      return;
    }
    final label = await _askText(
      title: tr(context, 'Переименовать аккаунт', 'Rename account'),
      hint: tr(context, 'Имя или удобная подпись', 'Name or a useful label'),
      action: tr(context, 'Сохранить', 'Save'),
      initial: account.label,
      maxLength: 48,
    );
    if (label == null || !mounted || label == account.label) return;
    final next = _accounts
        .map(
          (item) => item.id == account.id
              ? SavedAccount(
                  id: item.id,
                  label: label,
                  cookie: item.cookie,
                  expiresAt: item.expiresAt,
                  sessionExpired: item.sessionExpired,
                  groupId: item.groupId,
                  groupName: item.groupName,
                )
              : item,
        )
        .toList();
    try {
      await _store.save(next);
      _scheduleSummarySync();
      if (mounted) setState(() => _accounts = next);
    } catch (_) {
      if (mounted) {
        _message(
          tr(
            context,
            'Не удалось сохранить аккаунт.',
            'Could not save the account.',
          ),
        );
      }
    }
  }

  Future<void> _remove(SavedAccount account) async {
    if (_busy) return;
    if (serverAccountId(account.cookie) != null) {
      await _manageServerAccounts();
      return;
    }
    final confirmed = await showExpressiveDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: AaText(
          trf(context, 'Удалить {name}?', 'Delete {name}?', {
            'name': account.label,
          }),
          role: AaType.heading,
          weight: 400,
        ),
        content: AaText(
          tr(
            context,
            'Сохранённый вход будет удалён с устройства.',
            'The saved session will be removed from this device.',
          ),
        ),
        actions: [
          CampusButton.text(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr(context, 'Отмена', 'Cancel')),
          ),
          CampusButton.filled(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr(context, 'Удалить', 'Delete')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final next = _accounts.where((item) => item.id != account.id).toList();
    try {
      await NfcPassStore().remove(account.id);
      await _store.save(next);
      _scheduleSummarySync();
      if (mounted) {
        setState(() {
          _accounts = next;
          _selected.remove(account.id);
          _results.remove(account.id);
          _errors.remove(account.id);
        });
      }
    } catch (_) {
      if (mounted) {
        _message(
          tr(
            context,
            'Не удалось удалить аккаунт.',
            'Could not delete the account.',
          ),
        );
      }
    }
  }

  Future<void> _scan() async {
    if (_busy) return;
    if (widget.scanQr == null) {
      await _scanQueue();
      return;
    }
    if (_selected.isEmpty) {
      _message(
        tr(context, 'Сначала выберите аккаунты.', 'Select accounts first.'),
      );
      return;
    }
    setState(() => _scanning = true);
    String? raw;
    try {
      raw = await widget.scanQr!(context);
    } catch (_) {
      if (mounted) {
        _message(
          tr(
            context,
            'Не удалось открыть камеру.',
            'Could not open the camera.',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _scanning = false);
        _openPendingWidgetScan();
        _openPendingWidgetNfc();
      }
    }
    if (mounted && raw != null) await _submitLink(raw);
  }

  Future<void> _scanQueue({
    ScheduleLesson? lesson,
    List<SavedAccount>? overrideAccounts,
  }) async {
    if (_busy) return;
    final accounts =
        overrideAccounts ??
        _accounts.where((account) => _selected.contains(account.id)).toList();
    if (accounts.isEmpty) {
      _message(
        tr(context, 'Сначала выберите аккаунты.', 'Select accounts first.'),
      );
      return;
    }
    if (!Platform.isAndroid && !Platform.isIOS) {
      _message(
        tr(
          context,
          'Камера доступна на Android и iOS.',
          'The camera is available on Android and iOS.',
        ),
      );
      return;
    }
    setState(() {
      _scanning = true;
      _results.clear();
      _errors.clear();
    });
    final recorded = <String>{};
    final expiredRecorded = <String>{};
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => QueueScanPage(
            accounts: accounts,
            api: _api,
            onUpdate: (queue) {
              for (final account in accounts) {
                if (queue.expiredSessions.contains(account.id) &&
                    expiredRecorded.add(account.id)) {
                  unawaited(_markSessionExpired(account));
                }
                final result = queue.results[account.id];
                if (result?.state == ApprovalState.approved &&
                    recorded.add(account.id)) {
                  unawaited(_recordApproval(account, result!, lesson: lesson));
                }
              }
              if (!mounted) return;
              setState(() {
                _results
                  ..clear()
                  ..addAll(queue.results);
                _errors
                  ..clear()
                  ..addAll(queue.errors);
              });
            },
          ),
        ),
      );
      await _logStore.flush();
      await _refreshMarks();
    } catch (_) {
      if (mounted) {
        _message(
          tr(
            context,
            'Не удалось открыть камеру.',
            'Could not open the camera.',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _scanning = false);
        _openPendingWidgetScan();
        _openPendingWidgetNfc();
      }
    }
  }

  Future<void> _shareSessions() async {
    if (_busy) return;
    final accounts = _accounts.where((a) => _selected.contains(a.id)).toList();
    if (accounts.isEmpty) {
      _message(
        tr(context, 'Сначала выберите аккаунты.', 'Select accounts first.'),
      );
      return;
    }
    final method = await showChoicePage<String>(
      context,
      title: tr(context, 'Передать сессии', 'Share sessions'),
      options: [
        ChoiceOption(
          value: 'nearby',
          label: tr(context, 'Передать рядом', 'Share nearby'),
          supporting: tr(
            context,
            'Несколько телефонов в одной Wi‑Fi сети',
            'Multiple phones on the same Wi‑Fi',
          ),
        ),
        ChoiceOption(
          value: 'qr',
          label: tr(context, 'Передать через QR', 'Share by QR'),
        ),
      ],
    );
    if (!mounted || method == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => method == 'nearby'
            ? NearbySharePage(accounts: accounts)
            : SessionSharePage(accounts: accounts),
      ),
    );
  }

  Future<void> _importSessions() async {
    if (_busy) return;
    await _nfcPageKey.currentState?.deactivateQueue();
    if (!mounted) return;
    final method = await showChoicePage<String>(
      context,
      title: tr(context, 'Получить сессии', 'Receive sessions'),
      options: [
        ChoiceOption(
          value: 'nearby',
          label: tr(context, 'Получить рядом', 'Receive nearby'),
          supporting: tr(
            context,
            'Откройте этот экран на каждом получателе',
            'Open this on each receiving phone',
          ),
        ),
        ChoiceOption(
          value: 'qr',
          label: tr(context, 'Сканировать QR передачи', 'Scan transfer QR'),
        ),
      ],
    );
    if (!mounted || method == null) return;
    if (method == 'qr' && !Platform.isAndroid && !Platform.isIOS) {
      _message(
        tr(
          context,
          'Импорт через камеру доступен на Android и iOS.',
          'Camera import is available on Android and iOS.',
        ),
      );
      return;
    }
    final imported = await Navigator.of(context).push<List<SavedAccount>>(
      MaterialPageRoute(
        builder: (_) => method == 'nearby'
            ? const NearbyReceivePage()
            : const SessionImportPage(),
      ),
    );
    if (!mounted || imported == null) return;
    final known = {for (final account in _accounts) account.cookie: account};
    final added = <SavedAccount>[];
    final passes = <SavedAccount, int>{};
    final base = DateTime.now().microsecondsSinceEpoch;
    for (final account in imported) {
      var target = known[account.cookie];
      if (target == null) {
        target = SavedAccount(
          id: '${base}_${added.length}',
          label: account.label,
          cookie: account.cookie,
          expiresAt: account.expiresAt,
          sessionExpired: account.sessionExpired,
          groupId: account.groupId,
          groupName: account.groupName,
        );
        added.add(target);
        known[account.cookie] = target;
      }
      if (account.transferredPassNumber != null) {
        passes[target] = account.transferredPassNumber!;
      }
    }
    if (added.isEmpty && passes.isEmpty) {
      _message(
        tr(
          context,
          'Все эти аккаунты уже сохранены.',
          'All these accounts are already saved.',
        ),
      );
      return;
    }
    final next = [..._accounts, ...added];
    try {
      await _store.save(next);
      for (final entry in passes.entries) {
        await NfcPassStore().save(entry.key, entry.value);
      }

      _scheduleSummarySync();
      if (!mounted) return;
      setState(() {
        _accounts = next;
        _nfcPageKey = GlobalKey<NfcPassPageState>();
        _selected.addAll(added.map((a) => a.id));
      });
      _message(
        trf(context, 'Импортировано: {count}', 'Imported: {count}', {
          'count':
              added.length +
              passes.keys.where((a) => !added.contains(a)).length,
        }),
      );
    } catch (_) {
      if (mounted) {
        _message(
          tr(
            context,
            'Не удалось сохранить аккаунты.',
            'Could not save accounts.',
          ),
        );
      }
    }
  }

  Future<void> _pasteLink() async {
    if (_busy) return;
    if (_selected.isEmpty) {
      _message(
        tr(context, 'Сначала выберите аккаунты.', 'Select accounts first.'),
      );
      return;
    }
    final raw = await _askText(
      title: tr(context, 'Ссылка QR-кода', 'QR code link'),
      hint: 'https://pulse.mirea.ru/...?token=...',
      action: tr(context, 'Отправить', 'Submit'),
    );
    if (mounted && raw != null) await _submitLink(raw);
  }

  Future<void> _pasteLesson(
    ScheduleLesson lesson,
    List<SavedAccount> accounts,
  ) async {
    final raw = await _askText(
      title: tr(context, 'Ссылка QR-кода', 'QR code link'),
      hint: 'https://pulse.mirea.ru/...?token=...',
      action: tr(context, 'Отправить', 'Submit'),
    );
    if (mounted && raw != null) {
      await _submitLink(raw, lesson: lesson, overrideAccounts: accounts);
    }
  }

  Future<void> _submitLink(
    String raw, {
    ScheduleLesson? lesson,
    List<SavedAccount>? overrideAccounts,
  }) async {
    if (_submitting) return;
    final String token;
    try {
      token = attendanceTokenFromQr(raw);
    } on FormatException catch (error) {
      _message(error.message);
      return;
    }
    final accounts =
        overrideAccounts ??
        _accounts.where((account) => _selected.contains(account.id)).toList();
    if (accounts.isEmpty) {
      _message(
        tr(context, 'Сначала выберите аккаунты.', 'Select accounts first.'),
      );
      return;
    }
    setState(() {
      _submitting = true;
      _results.clear();
      _errors.clear();
    });
    // Every request starts immediately: the lecture QR token can rotate quickly.
    await Future.wait(
      accounts.map((account) async {
        try {
          final result = await _api.approve(token, account.cookie);
          if (result.state == ApprovalState.approved) {
            unawaited(_recordApproval(account, result, lesson: lesson));
          }
          if (mounted) setState(() => _results[account.id] = result);
        } catch (error) {
          if (error is PulseApiException && error.sessionExpired) {
            await _markSessionExpired(account);
          }
          if (mounted) {
            setState(
              () => _errors[account.id] = error is PulseApiException
                  ? error.message
                  : 'Ошибка сети. Попробуйте снова.',
            );
          }
        }
      }),
    );
    await _logStore.flush();
    await _refreshMarks();
    if (mounted) {
      setState(() => _submitting = false);
      _openPendingWidgetScan();
      _openPendingWidgetNfc();
    }
  }

  Future<void> _checkAccountSession(SavedAccount account) async {
    if (!_checkingSessions.add(account.id)) return;
    setState(
      () => _sessionChecks[account.id] = tr(
        context,
        'Проверяем сессию…',
        'Checking session…',
      ),
    );
    try {
      final result = await widget.sessionChecker(account);
      if (!mounted ||
          !_accounts.any(
            (item) => item.id == account.id && item.cookie == account.cookie,
          )) {
        return;
      }
      if (result.state == SessionCheckState.expired) {
        await _markSessionExpired(account);
      } else if (result.state == SessionCheckState.valid &&
          account.isExpiredAt(DateTime.now())) {
        final next = _accounts
            .map(
              (item) => item.id == account.id
                  ? SavedAccount(
                      id: item.id,
                      label: item.label,
                      cookie: item.cookie,
                      groupId: item.groupId,
                      groupName: item.groupName,
                      expiresAt:
                          item.expiresAt != null &&
                              item.expiresAt!.isAfter(DateTime.now())
                          ? item.expiresAt
                          : null,
                    )
                  : item,
            )
            .toList();
        setState(() => _accounts = next);
        await _store.save(next);
        _scheduleSummarySync();
      }
      if (!mounted) return;
      setState(
        () => _sessionChecks[account.id] = switch (result.state) {
          SessionCheckState.valid => tr(
            context,
            'Сессия действительна',
            'Session is valid',
          ),
          SessionCheckState.expired => tr(
            context,
            'Сессия истекла. Войдите снова.',
            'Session expired. Sign in again.',
          ),
          SessionCheckState.forbidden => tr(
            context,
            'Доступ к сервису пропусков запрещён. Обратитесь в поддержку МИРЭА.',
            'Pass service access denied. Contact MIREA support.',
          ),
          SessionCheckState.unavailable => tr(
            context,
            'Сервис недоступен. Сессию проверить не удалось.',
            'Service unavailable. Could not check the session.',
          ),
          SessionCheckState.invalidResponse => tr(
            context,
            'Некорректный ответ сервиса. Сессию проверить не удалось.',
            'Invalid service response. Could not check the session.',
          ),
        },
      );
    } catch (_) {
      if (mounted) {
        setState(
          () => _sessionChecks[account.id] = tr(
            context,
            'Не удалось проверить сессию.',
            'Could not check the session.',
          ),
        );
      }
    } finally {
      _checkingSessions.remove(account.id);
      if (mounted) setState(() {});
    }
  }

  Future<void> _markSessionExpired(SavedAccount account) async {
    if (!mounted) return;
    final next = _accounts
        .map(
          (item) => item.id == account.id && item.cookie == account.cookie
              ? SavedAccount(
                  id: item.id,
                  label: item.label,
                  cookie: item.cookie,
                  groupId: item.groupId,
                  groupName: item.groupName,
                  expiresAt: item.expiresAt,
                  sessionExpired: true,
                )
              : item,
        )
        .toList();
    setState(() => _accounts = next);
    try {
      await _store.save(next);
      _scheduleSummarySync();
    } catch (_) {
      // Keep the known expired status in memory if storage is unavailable.
    }
  }

  Future<void> _recordApproval(
    SavedAccount account,
    ApprovalResult result, {
    ScheduleLesson? lesson,
  }) async {
    try {
      await _logStore.add(
        AttendanceMark(
          accountId: account.id,
          accountLabel: account.label,
          at: DateTime.now(),
          groupId: account.groupId,
          lessonKey: lesson?.key,
          pulseLessonId: result.lessonId,
        ),
      );
    } catch (_) {
      if (mounted) {
        _message(
          tr(
            context,
            'Отметка подтверждена, но история не сохранилась.',
            'Attendance confirmed, but history could not be saved.',
          ),
        );
      }
    }
  }

  Future<void> _chooseGroup(Set<String> accountIds) async {
    if (_busy || accountIds.isEmpty) return;
    final group = await Navigator.of(context).push<ScheduleGroup>(
      MaterialPageRoute(builder: (_) => GroupPickerPage(api: _scheduleApi)),
    );
    if (!mounted || group == null) return;
    final next = _accounts
        .map(
          (item) => accountIds.contains(item.id)
              ? SavedAccount(
                  id: item.id,
                  label: item.label,
                  cookie: item.cookie,
                  expiresAt: item.expiresAt,
                  sessionExpired: item.sessionExpired,
                  groupId: group.id,
                  groupName: group.name,
                )
              : item,
        )
        .toList();
    try {
      await _store.save(next);
      _scheduleSummarySync();
      if (mounted) {
        setState(() {
          _accounts = next;
          _selected.retainAll(
            next.where(_matchesAttendanceGroup).map((a) => a.id),
          );
        });
      }
    } catch (_) {
      if (mounted) {
        _message(
          tr(context, 'Не удалось сохранить группу.', 'Could not save group.'),
        );
      }
    }
  }

  Widget _settingsButton(BuildContext context) {
    final updates = widget.updates;
    Widget button(bool available) => widget.useAdaptiveNavigation
        ? CampusButton.text(
            onPressed: _openSettings,
            child: Badge(
              isLabelVisible: available,
              child: Text(tr(context, 'Настройки', 'Settings')),
            ),
          )
        : CampusTextAction(
            onPressed: _openSettings,
            tooltip: tr(context, 'Настройки', 'Settings'),
            label: tr(context, 'Настройки', 'Settings'),
          );
    if (updates == null) return button(false);
    return AnimatedBuilder(
      animation: updates,
      builder: (context, _) => button(updates.updateAvailable),
    );
  }

  @override
  Widget build(BuildContext context) {
    final countsByAccount = _marks == null
        ? null
        : AttendanceCounts.fromMarks(_marks!);
    final content = Scaffold(
      extendBody: false,
      appBar: widget.useAdaptiveNavigation
          ? null
          : CampusAppBar(
              title: widget.legacyMode && Navigator.of(context).canPop()
                  ? Text(tr(context, 'Старый режим', 'Legacy'))
                  : CampusBrand(
                      width: 74,
                      height: 34,
                      label: tr(context, 'Логотип приложения', 'App logo'),
                    ),
              actions: [_settingsButton(context), const SizedBox(width: 8)],
              automaticallyImplyLeading: true,
            ),
      body: Column(
        children: [
          if (!widget.useAdaptiveNavigation)
            CampusNavigation(
              selectedIndex: _tab,
              onDestinationSelected: _changeTab,
              labels: [
                tr(context, 'Посещаемость', 'Attendance'),
                tr(context, 'Расписание', 'Schedule'),
                tr(context, 'Пропуска', 'Passes'),
              ],
            ),
          if (_tab == 0 && !_loading && !_loadError)
            AttendanceActionBar(
              selectedCount: _selected.length,
              busy: _busy,
              onScan: _scan,
              onPaste: _pasteLink,
            ),
          Expanded(
            child: Builder(
              builder: (context) => Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: _loading
                      ? const Center(child: CampusProgress.compact())
                      : _loadError
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                tr(
                                  context,
                                  'Не удалось загрузить сохранённые аккаунты.',
                                  'Could not load saved accounts.',
                                ),
                              ),
                              const SizedBox(height: 12),
                              CampusButton.filled(
                                onPressed: _load,
                                child: Text(tr(context, 'Повторить', 'Retry')),
                              ),
                            ],
                          ),
                        )
                      : IndexedStack(
                          index: _tab,
                          children: [
                            TickerMode(
                              enabled: _tab == 0,
                              child: AttendancePage(
                                accounts: _accounts,
                                selected: _selected,
                                groupId: _attendanceGroupId,
                                counts: countsByAccount,
                                results: _results,
                                errors: _errors,
                                sessionChecks: _sessionChecks,
                                checkingSessions: _checkingSessions,
                                busy: _busy,
                                submitting: _submitting,
                                legacyMode: widget.legacyMode,
                                onRefresh: () => _load(preserveSelection: true),
                                onAdd: _addAccounts,
                                onReceive: _importSessions,
                                onManage: (action) {
                                  switch (action) {
                                    case AttendanceAction.share:
                                      _shareSessions();
                                    case AttendanceAction.receive:
                                      _importSessions();
                                    case AttendanceAction.group:
                                      _chooseGroup(Set.of(_selected));
                                    case AttendanceAction.restore:
                                      _recoverSessions();
                                  }
                                },
                                onGroupChanged: (id) => setState(() {
                                  _attendanceGroupId = id;
                                  _selected
                                    ..clear()
                                    ..addAll(
                                      _accounts
                                          .where(_matchesAttendanceGroup)
                                          .map((a) => a.id),
                                    );
                                }),
                                onToggle: (account) {
                                  AppHaptics.selection();
                                  setState(() {
                                    if (!_selected.add(account.id)) {
                                      _selected.remove(account.id);
                                    }
                                  });
                                },
                                onToggleAll: (ids) => setState(() {
                                  if (ids.every(_selected.contains)) {
                                    _selected.removeAll(ids);
                                  } else {
                                    _selected.addAll(ids);
                                  }
                                }),
                                onCheckSession: _checkAccountSession,
                                onReauth: (account) => _login(replace: account),
                                onRename: _rename,
                                onGroup: (account) =>
                                    _chooseGroup({account.id}),
                                onRemove: _remove,
                              ),
                            ),
                            TickerMode(
                              enabled: _tab == 1,
                              child: _scheduleVisited
                                  ? SchedulePage(
                                      key: const ValueKey('schedule-tab'),
                                      active: _tab == 1,
                                      accounts: _accounts,
                                      api: _scheduleApi,
                                      log: _logStore,
                                      onScanLesson: (lesson, accounts) =>
                                          _scanQueue(
                                            lesson: lesson,
                                            overrideAccounts: accounts,
                                          ),
                                      onPasteLesson: _pasteLesson,
                                      initialDay: _scheduleDay,
                                      initialGroupId: _scheduleGroupId,
                                      onDayChanged: (day) => _scheduleDay = day,
                                      onGroupChanged: (id) =>
                                          _scheduleGroupId = id,
                                    )
                                  : const SizedBox.shrink(),
                            ),
                            // NFC is deliberately disposed on exit: its queue belongs
                            // to the visible screen and must stop when leaving it.
                            _tab == 2
                                ? SafeArea(
                                    top: false,
                                    child: NfcPassPage(
                                      requireAgreements: true,
                                      key: _nfcPageKey,
                                      accounts: _accounts,
                                      startOnOpen: _nfcStartOnOpen,
                                      onReauth: (account) =>
                                          _login(replace: account),
                                      onSessionExpired: _markSessionExpired,
                                    ),
                                  )
                                : const SizedBox.shrink(),
                            if (widget.useAdaptiveNavigation)
                              _settingsVisited
                                  ? SettingsPage(
                                      embedded: true,
                                      store: _settingsStore,
                                      accounts: _accounts,
                                      scheduleApi: _scheduleApi,
                                      language: widget.language,
                                      onLanguageChanged:
                                          widget.onLanguageChanged ?? (_) {},
                                      themeMode: widget.themeMode,
                                      onThemeModeChanged:
                                          widget.onThemeModeChanged ?? (_) {},
                                      updates: widget.updates,
                                    )
                                  : const SizedBox.shrink(),
                            if (_debugVisible)
                              TickerMode(
                                enabled: _tab == 4,
                                child: DebugMenuPage(
                                  embedded: true,
                                  loadReport: _loadDebugReport,
                                  updates: widget.updates,
                                ),
                              ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return PopScope(
      canPop: !widget.useAdaptiveNavigation || _tab == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && widget.useAdaptiveNavigation) _changeTab(0);
      },
      child: widget.useAdaptiveNavigation
          ? ScreenNavigation(
              debugVisible: _debugVisible,
              onRevealDebug: _revealDebug,
              selectedIndex: _tab,
              onSelected: _selectScreen,
              child: content,
            )
          : content,
    );
  }
}

class _TextInputDialog extends StatefulWidget {
  const _TextInputDialog({
    required this.title,
    required this.hint,
    required this.action,
    this.initial,
    this.maxLength,
  });
  final String title;
  final String hint;
  final String action;
  final String? initial;
  final int? maxLength;

  @override
  State<_TextInputDialog> createState() => _TextInputDialogState();
}

class _TextInputDialogState extends State<_TextInputDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isNotEmpty) Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: AaText(
      widget.title.toLowerCase(),
      role: AaType.heading,
      weight: 400,
    ),
    content: CampusTextField(
      controller: _controller,
      autofocus: true,
      maxLength: widget.maxLength,
      label: widget.title,
      placeholder: widget.hint,
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      CampusButton.text(
        onPressed: () => Navigator.pop(context),
        child: Text(tr(context, 'Отмена', 'Cancel')),
      ),
      CampusButton.filled(
        onPressed: _controller.text.trim().isEmpty ? null : _submit,
        child: Text(widget.action),
      ),
    ],
  );
}
