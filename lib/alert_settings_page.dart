import 'frontend/dashboard_card.dart';
import 'frontend/material_controls.dart';
import 'frontend/flclashx/shape.dart';

import 'package:antiattendance/frontend/typography.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'aa_id.dart';
import 'alert_copy.dart';
import 'alert_models.dart';
import 'alert_sync.dart';
import 'alerts_platform.dart';
import 'campus_design.dart';
import 'frontend/page_layout.dart';
import 'l10n.dart';
import 'server_api.dart';
import 'server_sessions.dart';

class AlertSettingsPage extends StatefulWidget {
  const AlertSettingsPage({
    super.key,
    this.platform = const NativeAppAlertsPlatform(),
  });
  final AppAlertsPlatform platform;
  @override
  State<AlertSettingsPage> createState() => _AlertSettingsPageState();
}

class _AlertSettingsPageState extends State<AlertSettingsPage>
    with WidgetsBindingObserver {
  AppAlertsState? _state;
  String? _scope, _error;
  bool _busy = false;
  StreamSubscription<void>? _identityChanges, _serverChanges;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _identityChanges = AaId.changes.listen((_) => _load());
    _serverChanges = ServerSessions.changes.listen((_) => _load());
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _identityChanges?.cancel();
    _serverChanges?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  String? get _currentScope {
    final server = ServerSessions.active, session = AaId.session;
    if (server == null || session == null) return null;
    return alertAccountScope(server.base.origin, AaId.url, session.userId);
  }

  AppAlertCopy get _copy =>
      AppAlertCopy(Localizations.localeOf(context).languageCode);

  Future<void> _load() async {
    final scope = _currentScope;
    if (_scope != scope && mounted) {
      setState(() {
        _state = null;
        _scope = scope;
        _error = null;
      });
    }
    if (scope == null) {
      if (mounted) {
        setState(() {
          _scope = null;
          _state = null;
        });
      }
      return;
    }
    try {
      final state = await widget.platform.state(scope);
      if (mounted && _currentScope == scope) {
        setState(() {
          _scope = scope;
          _state = state;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = tr(
            context,
            'Не удалось загрузить настройки.',
            'Could not load notification settings.',
          ),
        );
      }
    }
  }

  Future<void> _save(AppAlertPreferences preferences) async {
    if (_busy || _scope == null || _state == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final scope = _scope!;
    try {
      if (preferences.enabled && !_state!.permission) {
        await widget.platform.requestPermission();
      }
      if (_currentScope != scope) return;
      final current = await widget.platform.state(scope);
      final saved = await widget.platform.configure(
        scope,
        current,
        preferences,
        _copy,
      );
      if (!saved) throw StateError('Account changed');
      await _load();
      final server = ServerSessions.active;
      if (server != null && _currentScope == scope && preferences.enabled) {
        final synced = await AppAlertSync(
          api: AaServerApi(server),
          platform: widget.platform,
          scope: scope,
          isCurrent: () => _currentScope == scope,
          copy: _copy,
        ).sync();
        if (!synced && mounted && _currentScope == scope) {
          setState(
            () => _error = tr(
              context,
              'Настройки сохранены. Данные обновятся при подключении к сети.',
              'Settings saved. Alerts will update when the connection returns.',
            ),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = tr(
            context,
            'Не удалось сохранить настройки. Повторите попытку.',
            'Could not save settings. Try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _toggle(
    String title,
    String description,
    bool value,
    ValueChanged<bool> change,
  ) => CampusListItem(
    showDivider: false,
    headline: title,
    supportingText: description,
    onTap: _busy ? null : () => change(!value),
    trailing: CampusSwitch(
      label: title,
      value: value,
      onChanged: _busy ? null : change,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final state = _state, prefs = _state?.preferences;
    return CampusScaffold(
      scrollBehind: true,
      appBar: CampusAppBar(
        title: Text(tr(context, 'Уведомления', 'Notifications')),
      ),
      body: TopBarScroll(
        builder: (inset) => ListView(
          padding: inset + AaPageLayout.insets(context),
          children: [
            if (_error != null) ...[
              AaText(_error!, color: context.appearance.danger),
              CampusButton.text(
                onPressed: _busy ? null : _load,
                child: Text(tr(context, 'Повторить', 'Retry')),
              ),
            ],
            if (state == null && _currentScope != null && _error == null)
              const CampusProgress.compact(),
            if (_currentScope == null)
              AaText(
                tr(
                  context,
                  'Войдите в AA ID, чтобы настроить уведомления.',
                  'Sign in to AA ID to set up notifications.',
                ),
              ),
            if (state != null && prefs != null) ...[
              if (_busy) const CampusProgress.compact(),
              DashboardCard(
                radius: AppRadius.xl,
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    _toggle(
                      tr(context, 'Запросы и пропуска', 'Requests and passes'),
                      tr(
                        context,
                        'Новые запросы, доступ к пропускам и изменения доступа.',
                        'New requests, shared passes and access changes.',
                      ),
                      prefs.requests,
                      (v) => _save(prefs.copyWith(requests: v)),
                    ),
                    _toggle(
                      tr(context, 'Следующее занятие', 'Next class'),
                      tr(
                        context,
                        'Напоминание перед занятием вашей группы.',
                        'A reminder before your group’s next class.',
                      ),
                      prefs.classes,
                      (v) => _save(prefs.copyWith(classes: v)),
                    ),
                    if (prefs.classes)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: AaPicker(
                          label: tr(context, 'Следующее занятие', 'Next class'),
                          selected: const [
                            5,
                            10,
                            15,
                            30,
                          ].indexOf(prefs.leadMinutes),
                          options: [
                            for (final minutes in [5, 10, 15, 30])
                              '$minutes ${tr(context, 'мин', 'min')}',
                          ],
                          onChanged: _busy
                              ? null
                              : (index) => _save(
                                  prefs.copyWith(
                                    leadMinutes: const [5, 10, 15, 30][index],
                                  ),
                                ),
                        ),
                      ),
                    _toggle(
                      tr(context, 'Когда нужен вход', 'Sign-in needed'),
                      tr(
                        context,
                        'Сообщать, если нужно снова войти в аккаунт.',
                        'Let you know when your account needs to reconnect.',
                      ),
                      prefs.signIn,
                      (v) => _save(prefs.copyWith(signIn: v)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              DashboardCard(
                radius: AppRadius.xl,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AaText(
                      tr(context, 'Доставка', 'Delivery'),
                      role: AaType.heading,
                    ),
                    const SizedBox(height: 12),
                    AaText(
                      state.permission
                          ? tr(
                              context,
                              'Уведомления разрешены Android.',
                              'Notifications are allowed by Android.',
                            )
                          : tr(
                              context,
                              'Android блокирует уведомления. Разрешите их в настройках устройства.',
                              'Android is blocking notifications. Allow them in device settings.',
                            ),
                    ),
                    CampusButton.text(
                      onPressed: () => widget.platform.openSystemSettings(),
                      child: Text(
                        tr(context, 'Настройки Android', 'Android settings'),
                      ),
                    ),
                    if (prefs.classes && !state.exact) ...[
                      AaText(
                        tr(
                          context,
                          'Время напоминаний приблизительное. Для точного времени разрешите будильники и напоминания.',
                          'Reminder timing is approximate. Allow alarms and reminders for precise timing.',
                        ),
                      ),
                      CampusButton.text(
                        onPressed: () =>
                            widget.platform.openSystemSettings(exact: true),
                        child: Text(
                          tr(context, 'Точное время', 'Precise timing'),
                        ),
                      ),
                    ],
                    AaText(
                      tr(
                        context,
                        'Запросы проверяются периодически; в фоне возможна задержка. Напоминания о занятиях работают по сохранённому расписанию.',
                        'Requests are checked periodically and may arrive later in the background. Class reminders use the last saved schedule.',
                      ),
                      role: AaType.caption,
                      color: context.appearance.secondary,
                    ),
                    const SizedBox(height: 16),
                    CampusButton.text(
                      onPressed: _busy || _scope == null
                          ? null
                          : () async {
                              final sent = await widget.platform
                                  .testNotification(_scope!, _copy);
                              if (mounted) {
                                setState(
                                  () => _error = sent
                                      ? tr(
                                          context,
                                          'Проверочное уведомление отправлено.',
                                          'Test notification sent.',
                                        )
                                      : tr(
                                          context,
                                          'Уведомление заблокировано. Проверьте настройки Android.',
                                          'Notification blocked. Check Android settings.',
                                        ),
                                );
                              }
                            },
                      child: Text(
                        tr(
                          context,
                          'Проверить уведомления',
                          'Send a test notification',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
