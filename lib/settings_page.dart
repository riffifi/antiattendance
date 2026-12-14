import 'dock_editor.dart';
import 'quick_pass.dart';
import 'app_haptics.dart';

import 'package:antiattendance/frontend/typography.dart';

import 'updates_page.dart';
import 'alert_settings_page.dart';
import 'schedule_storage_page.dart';
import 'frontend/settings_view.dart';
import 'frontend/flclashx/icons/app_glyphs.dart';
import 'frontend/flclashx/icons/glyph_icon.dart';
import 'frontend/page_layout.dart';
import 'session_server_page.dart';
import 'aa_id_page.dart';
import 'server_api.dart';
import 'server_profile_page.dart';
import 'campus_design.dart';

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'about_page.dart';
import 'app_settings.dart';
import 'app_tutorial.dart';
import 'accounts.dart';
import 'server_sessions.dart';
import 'session_server_sync.dart';
import 'schedule_api.dart';
import 'group_picker_page.dart';
import 'app_theme.dart';
import 'l10n.dart';
import 'nfc_diagnostics_page.dart';
import 'turnstile_probe_page.dart';
import 'update_service.dart';
import 'study_summary.dart';
import 'study_summary_page.dart';
import 'widget_preview.dart';

import 'package:flutter/services.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.store,
    required this.language,
    required this.onLanguageChanged,
    this.accent = AppAccent.teal,
    this.onAccentChanged,
    this.themeMode = AppThemeMode.light,
    this.onThemeModeChanged,
    this.embedded = false,
    this.serverManaged = false,
    this.updates,
    this.downloadApk,
    this.installApk,
    this.scheduleApi,
    this.accounts = const [],
  });

  final bool embedded;
  final bool serverManaged;
  final ScheduleApi? scheduleApi;
  final List<SavedAccount> accounts;
  final AppSettingsStore store;
  final String? language;
  final ValueChanged<String?> onLanguageChanged;
  final AppAccent accent;
  final ValueChanged<AppAccent>? onAccentChanged;
  final AppThemeMode themeMode;
  final ValueChanged<AppThemeMode>? onThemeModeChanged;
  final UpdateController? updates;
  final Future<File> Function(
    AppRelease release,
    void Function(int received, int? total) onProgress,
  )?
  downloadApk;
  final Future<void> Function(File apk)? installApk;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late String? _language = widget.language;
  late AppAccent _accent = widget.accent;
  late AppThemeMode _themeMode = widget.themeMode;
  bool _saving = false;
  bool _sounds = true;
  int _soundRevision = 0;
  bool _pageOpen = false;
  bool _daySummary = false;
  bool _summarySaving = false;
  bool _summaryTouched = false;
  ScheduleGroup? _myGroup;

  @override
  void initState() {
    super.initState();
    widget.store
        .interfaceSounds()
        .then((value) {
          if (mounted && _soundRevision == 0) setState(() => _sounds = value);
        })
        .catchError((Object _) {});
    widget.store
        .loadMyGroup()
        .then((value) {
          if (mounted) setState(() => _myGroup = value);
        })
        .catchError((Object _) {});
    widget.store
        .loadDaySummaryEnabled()
        .then((value) {
          if (mounted && !_summaryTouched) setState(() => _daySummary = value);
        })
        .catchError((Object _) {});
  }

  Future<void> _chooseMyGroup() async {
    final groups = <int, ScheduleGroup>{
      for (final a in widget.accounts)
        if (a.groupId != null)
          a.groupId!: ScheduleGroup(
            id: a.groupId!,
            name: a.groupName ?? '${a.groupId}',
          ),
    };
    final preferred = _myGroup;
    if (preferred != null) {
      groups[preferred.id] = preferred;
    }
    try {
      for (final group
          in await ServerSessions.active?.groups() ?? <ScheduleGroup>[]) {
        groups[group.id] = group;
      }
    } catch (_) {
      /* Local groups and university search remain available offline. */
    }
    if (!mounted) return;
    final result = await Navigator.of(context).push<Object>(
      MaterialPageRoute(
        builder: (_) => _SettingsChoicePage(
          title: tr(context, 'Моя группа', 'My group'),
          options: [
            _SettingsChoice(
              title: tr(context, 'Все группы', 'All groups').toLowerCase(),
              selected: _myGroup == null,
              value: 'all',
            ),
            for (final group in groups.values)
              _SettingsChoice(
                title: group.name,
                selected: group.id == _myGroup?.id,
                value: group,
              ),
            _SettingsChoice(
              title: tr(context, 'Найти группу', 'Find a group').toLowerCase(),
              selected: false,
              value: 'search',
            ),
          ],
        ),
      ),
    );
    if (!mounted || result == null) return;
    ScheduleGroup? group;
    if (result == 'search') {
      group = await Navigator.of(context).push<ScheduleGroup>(
        MaterialPageRoute(
          builder: (_) =>
              GroupPickerPage(api: widget.scheduleApi ?? ScheduleApi()),
        ),
      );
      if (!mounted || group == null) return;
    } else if (result is ScheduleGroup) {
      group = result;
    }
    setState(() => _saving = true);
    try {
      await widget.store.saveMyGroup(group);
      final client = ServerSessions.active;
      client?.setGroupFilter(group?.id);
      if (client != null) {
        await ServerSessions.saveSnapshot();
        await SessionAutoSync.sync();
        client.watch();
        ServerSessions.notify();
      }
      if (mounted) setState(() => _myGroup = group);
    } catch (_) {
      if (mounted) {
        CampusNotice.show(
          context,
          message: tr(
            context,
            'Не удалось сохранить группу.',
            'Could not save group.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _chooseSummary(bool enabled) async {
    if (_summarySaving || enabled == _daySummary) return;
    final previous = _daySummary;
    var committed = false;
    var nativeChanged = false;
    setState(() {
      _summaryTouched = true;
      _summarySaving = true;
      _daySummary = enabled;
    });
    try {
      if (enabled) {
        final allowed =
            await studySummaryChannel.invokeMethod<bool>('requestPermission') ??
            false;
        if (!allowed) {
          if (mounted) {
            CampusNotice.show(
              context,
              message: tr(
                context,
                'Разрешите уведомления в настройках Android.',
                'Allow notifications in Android settings.',
              ),
            );
          }
          return;
        }
      }
      await studySummaryChannel.invokeMethod('enable', {'enabled': enabled});
      nativeChanged = true;
      await widget.store.saveDaySummaryEnabled(enabled);
      committed = true;
      if (enabled) {
        final service = StudySummaryService(settings: widget.store);
        unawaited(
          service.sync().catchError((Object _) {}).whenComplete(service.close),
        );
      }
    } catch (_) {
      if (nativeChanged) {
        try {
          await studySummaryChannel.invokeMethod('enable', {
            'enabled': previous,
          });
          await widget.store.saveDaySummaryEnabled(previous);
        } catch (_) {
          // The original failure is reported below; retry remains available.
        }
      }
      if (mounted) {
        CampusNotice.show(
          context,
          message: tr(
            context,
            'Не удалось обновить расписание уведомлений. Повторите при подключении к сети.',
            'Could not update notification schedules. Retry when online.',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          if (!committed) _daySummary = previous;
          _summarySaving = false;
        });
      }
    }
  }

  Future<void> _pinScanWidget() async {
    final compact = await showWidgetPreview(context, nfc: false);
    if (compact == null || !mounted) return;
    try {
      final supported = await const MethodChannel(
        'antiattendance/launcher_widget',
      ).invokeMethod<bool>('pinScanWidget', {'compact': compact});
      if (supported != true && mounted) {
        CampusNotice.show(
          context,
          message: tr(
            context,
            'Добавьте виджет через меню виджетов на главном экране.',
            'Add the widget from your home screen’s widget picker.',
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        CampusNotice.show(
          context,
          message: tr(
            context,
            'Не удалось добавить виджет.',
            'Could not add the widget.',
          ),
        );
      }
    }
  }

  @override
  void didUpdateWidget(covariant SettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_saving) return;
    if (widget.accent != oldWidget.accent) _accent = widget.accent;
    if (widget.language != oldWidget.language) _language = widget.language;
    if (widget.themeMode != oldWidget.themeMode) _themeMode = widget.themeMode;
  }

  Future<void> _choose(String? language) async {
    if (_saving || language == _language) return;
    setState(() => _saving = true);
    try {
      await widget.store.saveLanguage(language);
      if (!mounted) return;
      setState(() => _language = language);
      widget.onLanguageChanged(language);
    } catch (_) {
      if (!mounted) return;
      CampusNotice.show(
        context,
        message: tr(
          context,
          'Не удалось сохранить язык.',
          'Could not save language.',
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _chooseTheme(AppThemeMode mode) async {
    if (_saving || mode == _themeMode) return;
    final previous = _themeMode;
    setState(() {
      _saving = true;
      _themeMode = mode;
    });
    widget.onThemeModeChanged?.call(mode);
    try {
      await widget.store.saveThemeMode(mode);
    } catch (_) {
      if (mounted) {
        setState(() => _themeMode = previous);
        widget.onThemeModeChanged?.call(previous);
        _saveAppearanceError();
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _chooseAccent(AppAccent accent) async {
    if (_saving || accent == _accent) return;
    setState(() => _saving = true);
    try {
      await widget.store.saveAccent(accent);
      if (mounted) {
        setState(() => _accent = accent);
        widget.onAccentChanged?.call(accent);
      }
    } catch (_) {
      if (mounted) _saveAppearanceError();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _saveAppearanceError() => CampusNotice.show(
    context,
    message: tr(
      context,
      'Не удалось сохранить оформление.',
      'Could not save appearance.',
    ),
  );

  static const _languages = <String, String>{
    'ru': 'Русский',
    'en': 'English',
    'fr': 'Français',
    'pt': 'Português',
    'zh': '简体中文',
  };

  String _themeLabel(AppThemeMode mode) => switch (mode) {
    AppThemeMode.light => tr(context, 'Светлая', 'Light'),
    AppThemeMode.dark => tr(context, 'Тёмная', 'Dark'),
    AppThemeMode.amoled => tr(context, 'Чёрная (AMOLED)', 'Black (AMOLED)'),
  };
  Future<void> _chooseSounds(bool value) async {
    if (_saving) return;
    ++_soundRevision;
    setState(() => _saving = true);
    try {
      await widget.store.saveInterfaceSounds(value);
      if (mounted) {
        setState(() => _sounds = value);
        AppHaptics.soundsEnabled = value;
      }
    } catch (_) {
      if (mounted) _saveAppearanceError();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openPage(Widget page) async {
    if (_pageOpen) return;
    _pageOpen = true;
    try {
      await Navigator.of(context)
          .push<void>(MaterialPageRoute(builder: (_) => page));
    } finally {
      _pageOpen = false;
    }
    if (!mounted) return;
    final revision = _soundRevision;
    try {
      final sounds = await widget.store.interfaceSounds();
      if (mounted && revision == _soundRevision) {
        setState(() => _sounds = sounds);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => CampusScaffold(
    scrollBehind: true,
    safeBottom: !widget.embedded,
    appBar: widget.embedded
        ? null
        : CampusAppBar(
            title: Text(tr(context, 'Настройки', 'Settings')),
            automaticallyImplyLeading: true,
          ),
    body: SettingsView(
      embedded: widget.embedded,
      sections: [
        SettingsSection(
          tr(context, 'Аккаунт и синхронизация', 'Account & sync'),
          [
            if (widget.serverManaged && ServerSessions.active != null)
              CampusListItem(
                navigation: true,
                showDivider: true,
                headline: tr(context, 'Мой профиль', 'My profile'),
                leading: const GlyphIcon(AppGlyphs.profiles, size: 22),
                supportingText: tr(
                  context,
                  'Имя и username',
                  'Name and username',
                ),
                onTap: () => _openPage(
                  ServerProfilePage(api: AaServerApi(ServerSessions.active!)),
                ),
              ),
            if (widget.serverManaged &&
                ServerSessions.active != null &&
                Theme.of(context).platform == TargetPlatform.android)
              CampusListItem(
                headline: tr(context, 'Быстрый проход', 'Quick scan'),
                leading: const Icon(Icons.nfc_rounded),
                navigation: true,
                onTap: () => _openPage(
                  QuickPassPage(api: AaServerApi(ServerSessions.active!)),
                ),
              ),
            if (!widget.serverManaged)
              CampusListItem(
                navigation: true,
                showDivider: true,
                headline: 'AA ID',
                supportingText: tr(
                  context,
                  'Ваш аккаунт, устройства и выход',
                  'Your account, devices and sign-out',
                ),
                onTap: () => _openPage(const AaIdAccountPage()),
              ),
            CampusListItem(
              navigation: true,
              showDivider: true,
              headline: tr(context, 'Сервер сессий', 'Session server'),
              leading: const GlyphIcon(AppGlyphs.devices, size: 22),
              supportingText: tr(
                context,
                'Адрес сервера и автоматическая синхронизация',
                'Server address and automatic synchronization',
              ),
              onTap: () => _openPage(const SessionServerPage()),
            ),
            if (!widget.serverManaged) ...[
              CampusListItem(
                navigation: true,
                showDivider: true,
                headline: tr(context, 'Моя группа', 'My group'),
                leading: const GlyphIcon(AppGlyphs.profiles, size: 22),
                supportingText:
                    _myGroup?.name ?? tr(context, 'Все группы', 'All groups'),
                onTap: _saving ? null : _chooseMyGroup,
              ),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: AaText(
                  tr(
                    context,
                    'С сервера загружаются только аккаунты и пропуска выбранной группы.',
                    'Only the selected group’s accounts and passes are fetched from the server.',
                  ),
                  role: AaType.caption,
                  color: context.appearance.secondary,
                ),
              ),
            ],
          ],
        ),
        SettingsSection(tr(context, 'Оформление', 'Appearance'), [
          if (widget.serverManaged)
            CampusListItem(
              headline: tr(context, 'Панель навигации', 'Navigation bar'),
              leading: const Icon(Icons.view_week_outlined),
              navigation: true,
              onTap: () => _openPage(DockEditor(store: widget.store)),
            ),
          SettingsChoiceRow<AppThemeMode>(
            title: tr(context, 'Тема', 'Theme'),
            leading: const GlyphIcon(AppGlyphs.paintbrush, size: 22),
            value: _themeMode,
            options: {
              for (final mode in AppThemeMode.values) mode: _themeLabel(mode),
            },
            onChanged: _saving ? null : _chooseTheme,
          ),
          if (widget.onAccentChanged != null)
            SettingsChoiceRow<AppAccent>(
              title: tr(context, 'Акцентный цвет', 'Accent color'),
              value: _accent,
              iconFor: (accent) => SizedBox.square(
                dimension: 18,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: accent.color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              options: {
                AppAccent.teal: tr(context, 'Бирюзовый', 'Teal'),
                AppAccent.blue: tr(context, 'Синий', 'Blue'),
                AppAccent.violet: tr(context, 'Фиолетовый', 'Violet'),
                AppAccent.amber: tr(context, 'Янтарный', 'Amber'),
                AppAccent.rose: tr(context, 'Розовый', 'Rose'),
                AppAccent.green: tr(context, 'Зелёный', 'Green'),
              },
              onChanged: _saving ? null : _chooseAccent,
            ),
          SettingsChoiceRow<String?>(
            title: tr(context, 'Язык приложения', 'App language'),
            leading: const GlyphIcon(AppGlyphs.language, size: 22),
            value: _language,
            options: {
              null: tr(context, 'Как на телефоне', 'Use phone language'),
              ..._languages,
            },
            onChanged: _saving ? null : _choose,
          ),
          CampusListItem(
            headline: tr(context, 'Звуки интерфейса', 'Interface sounds'),
            leading: const GlyphIcon(AppGlyphs.bolt, size: 22),
            onTap: _saving ? null : () => _chooseSounds(!_sounds),
            trailing: CampusSwitch(
              label: tr(context, 'Звуки интерфейса', 'Interface sounds'),
              value: _sounds,
              onChanged: _saving ? null : _chooseSounds,
            ),
          ),
        ]),
        if (Theme.of(context).platform == TargetPlatform.android)
          SettingsSection(tr(context, 'Каждый день', 'Daily tools'), [
            CampusListItem(
              navigation: true,
              showDivider: true,
              headline: tr(context, 'Уведомления', 'Notifications'),
              leading: const GlyphIcon(AppGlyphs.info, size: 22),
              supportingText: tr(
                context,
                'Запросы, занятия и напоминания о входе',
                'Requests, classes and sign-in reminders',
              ),
              onTap: () => _openPage(const AlertSettingsPage()),
            ),
            CampusListItem(
              showDivider: true,
              headline: tr(context, 'Итоги учебного дня', 'Study day summary'),
              leading: const GlyphIcon(AppGlyphs.clock, size: 22),
              supportingText: tr(
                context,
                'После последнего занятия: подтверждения каждого человека и истёкшие сессии.',
                'After the last class: each person’s confirmations and expired sessions.',
              ),
              trailing: CampusSwitch(
                label: tr(context, 'Итоги учебного дня', 'Study day summary'),
                value: _daySummary,
                onChanged: _summarySaving ? null : _chooseSummary,
              ),
              onTap: _summarySaving ? null : () => _chooseSummary(!_daySummary),
            ),
            CampusListItem(
              navigation: true,
              showDivider: true,
              headline: tr(context, 'Последние итоги', 'Last summary'),
              leading: const GlyphIcon(AppGlyphs.checkCircle, size: 22),
              onTap: _saving ? null : () => _openPage(const StudySummaryPage()),
            ),
            CampusListItem(
              showDivider: true,
              headline: tr(context, 'Виджет отметки всех', 'Mark-all widget'),
              leading: const GlyphIcon(AppGlyphs.qrCode, size: 22),
              supportingText: tr(
                context,
                'Предпросмотр виджета',
                'Widget preview',
              ),
              onTap: _pinScanWidget,
            ),
          ]),
        SettingsSection(tr(context, 'Данные', 'Data & storage'), [
          CampusListItem(
            navigation: true,
            showDivider: true,
            headline: tr(context, 'Расписания без сети', 'Offline schedules'),
            leading: const GlyphIcon(AppGlyphs.clock, size: 22),
            supportingText: tr(
              context,
              'Просмотр и очистка сохранённых недель',
              'Review and clear saved weeks',
            ),
            onTap: () => _openPage(const ScheduleStoragePage()),
          ),
        ]),
        SettingsSection(tr(context, 'Приложение', 'App'), [
          CampusListItem(
            navigation: true,
            headline: tr(context, 'Как пользоваться', 'How to use'),
            onTap: () => _openPage(
              Builder(
                builder: (context) => AppTutorial(
                  settings: widget.store,
                  language: _language,
                  themeMode: _themeMode,
                  onLanguageChanged: (value) {
                    setState(() => _language = value);
                    widget.onLanguageChanged(value);
                  },
                  onThemeModeChanged: (value) {
                    setState(() => _themeMode = value);
                    widget.onThemeModeChanged?.call(value);
                  },
                  onComplete: () async {
                    Navigator.of(context).pop();
                  },
                ),
              ),
            ),
          ),
          if (widget.updates != null)
            AnimatedBuilder(
              animation: widget.updates!,
              builder: (context, _) => CampusListItem(
                navigation: true,
                showDivider: true,
                headline: tr(context, 'Обновления', 'Updates'),
                leading: const GlyphIcon(AppGlyphs.refresh, size: 22),
                supportingText: widget.updates!.updateAvailable
                    ? trf(
                        context,
                        'Доступна версия {version}',
                        'Version {version} is available',
                        {'version': widget.updates!.release!.tag},
                      )
                    : tr(context, 'Проверить', 'Check now'),
                onTap: () => _openPage(
                  UpdatesPage(
                    updates: widget.updates!,
                    downloadApk: widget.downloadApk,
                    installApk: widget.installApk,
                  ),
                ),
              ),
            ),
          CampusListItem(
            navigation: true,
            showDivider: true,
            headline: tr(context, 'О AntiAttendance', 'About AntiAttendance'),
            leading: const GlyphIcon(AppGlyphs.info, size: 22),
            onTap: () => _openPage(const AboutPage()),
          ),
        ]),
        if (!widget.serverManaged)
          SettingsSection(tr(context, 'Тестирование', 'Testing'), [
            CampusListItem(
              navigation: true,
              showDivider: true,
              headline: tr(context, 'Проверка NFC', 'NFC diagnostics'),
              supportingText: tr(
                context,
                'Посмотреть сведения о найденном NFC-устройстве',
                'View detected NFC connection details',
              ),
              onTap: () => _openPage(const NfcDiagnosticsPage()),
            ),
            CampusListItem(
              navigation: true,
              showDivider: true,
              headline: tr(context, 'Сигнал турникета', 'Turnstile signal'),
              supportingText: tr(
                context,
                'Посмотреть опрос NFC-считывателя',
                'Observe NFC reader polling',
              ),
              onTap: () => _openPage(const TurnstileProbePage()),
            ),
          ]),
      ],
    ),
  );
}

class _SettingsChoice {
  const _SettingsChoice({
    required this.title,
    required this.selected,
    required this.value,
  });
  final String title;
  final bool selected;
  final Object value;
}

class _SettingsChoicePage extends StatefulWidget {
  const _SettingsChoicePage({required this.title, required this.options});
  final String title;
  final List<_SettingsChoice> options;
  @override
  State<_SettingsChoicePage> createState() => _SettingsChoicePageState();
}

class _SettingsChoicePageState extends State<_SettingsChoicePage> {
  bool _choosing = false;
  @override
  Widget build(BuildContext context) => CampusScaffold(
    scrollBehind: true,
    appBar: CampusAppBar(title: Text(widget.title)),
    body: TopBarScroll(
      builder: (inset) => SingleChildScrollView(
        padding: inset + AaPageLayout.insets(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final option in widget.options)
              CampusListItem(
                showDivider: true,
                headline: option.title,
                trailing: option.selected
                    ? Icon(
                        Icons.check_rounded,
                        size: 20,
                        color: context.appearance.accent,
                      )
                    : null,
                onTap: _choosing
                    ? null
                    : () {
                        if (_choosing ||
                            !(ModalRoute.of(context)?.isCurrent ?? false)) {
                          return;
                        }
                        setState(() => _choosing = true);
                        Navigator.of(context).pop(option.value);
                      },
              ),
          ],
        ),
      ),
    ),
  );
}
