import 'frontend/ambient_background.dart';
import 'frontend/flclashx/icons/app_glyphs.dart';
import 'frontend/flclashx/icons/glyph_icon.dart';
import 'frontend/flclashx/shape.dart';
import 'frontend/dashboard_card.dart';
import 'frontend/flclashx/chip.dart';
import 'frontend/settings_view.dart';
import 'app_haptics.dart';

import 'package:antiattendance/frontend/typography.dart';
import 'package:material_ui/material_ui.dart';

import 'campus_design.dart';
import 'l10n.dart';
import 'app_settings.dart';
import 'app_theme.dart';

/// A local, skippable introduction. It never signs in or submits attendance.
class AppTutorial extends StatefulWidget {
  const AppTutorial({
    super.key,
    required this.onComplete,
    this.settings,
    this.language,
    this.themeMode = AppThemeMode.light,
    this.onLanguageChanged,
    this.onThemeModeChanged,
  });
  final AppSettingsStore? settings;
  final String? language;
  final AppThemeMode themeMode;
  final ValueChanged<String?>? onLanguageChanged;
  final ValueChanged<AppThemeMode>? onThemeModeChanged;
  final Future<void> Function() onComplete;
  @override
  State<AppTutorial> createState() => _AppTutorialState();
}

class _AppTutorialState extends State<AppTutorial> {
  final _pages = PageController();
  int _step = 0;
  bool _finishing = false;
  bool _saving = false, _sounds = true;
  int _soundRevision = 0;
  late String? _language = widget.language;
  late AppThemeMode _theme = widget.themeMode;
  AppSettingsStore get _store => widget.settings ?? AppSettingsStore();
  static const languages = {
    'ru': 'Русский',
    'en': 'English',
    'fr': 'Français',
    'pt': 'Português',
    'zh': '简体中文',
  };
  @override
  void initState() {
    super.initState();
    _store
        .interfaceSounds()
        .then((v) {
          if (mounted && _soundRevision == 0) setState(() => _sounds = v);
        })
        .catchError((Object _) {});
  }

  @override
  void didUpdateWidget(AppTutorial oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_saving) {
      if (oldWidget.language != widget.language) _language = widget.language;
      if (oldWidget.themeMode != widget.themeMode) _theme = widget.themeMode;
    }
  }

  String _themeLabel(AppThemeMode mode) => switch (mode) {
    AppThemeMode.light => tr(context, 'Светлая', 'Light'),
    AppThemeMode.dark => tr(context, 'Тёмная', 'Dark'),
    AppThemeMode.amoled => tr(context, 'Чёрная (AMOLED)', 'Black (AMOLED)'),
  };
  Future<void> _chooseLanguage(String? value) async {
    if (_saving || _finishing) return;
    setState(() => _saving = true);
    try {
      await _store.saveLanguage(value);
      if (mounted) {
        setState(() => _language = value);
        widget.onLanguageChanged?.call(value);
      }
    } catch (_) {
      if (mounted) {
        CampusNotice.show(
          context,
          message: tr(
            context,
            'Не удалось сохранить язык.',
            'Could not save language.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _chooseTheme(AppThemeMode mode) async {
    if (_saving || _finishing) return;
    setState(() => _saving = true);
    try {
      await _store.saveThemeMode(mode);
      if (mounted) {
        setState(() => _theme = mode);
        widget.onThemeModeChanged?.call(mode);
      }
    } catch (_) {
      if (mounted) {
        CampusNotice.show(
          context,
          message: tr(
            context,
            'Не удалось сохранить оформление.',
            'Could not save appearance.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _setSounds(bool value) async {
    if (_saving || _finishing) return;
    ++_soundRevision;
    setState(() => _saving = true);
    try {
      await _store.saveInterfaceSounds(value);
      if (!mounted) return;
      setState(() => _sounds = value);
      AppHaptics.soundsEnabled = value;
    } catch (_) {
      if (mounted) {
        CampusNotice.show(
          context,
          message: tr(
            context,
            'Не удалось сохранить оформление.',
            'Could not save appearance.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _finish() async {
    if (_finishing || _saving) return;
    setState(() => _finishing = true);
    try {
      await widget.onComplete();
    } catch (_) {
      if (mounted) setState(() => _finishing = false);
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final steps = [
      (
        tr(context, 'Добро пожаловать в AA', 'Welcome to AA'),
        tr(
          context,
          'Выберите язык и оформление. Всё это можно изменить в настройках позже.',
          'Choose your language and appearance. You can change these later in Settings.',
        ),
      ),
      (
        'AA ID',
        tr(
          context,
          'Войдите через МИРЭА один раз. AA ID подключит вашу группу и доступные вам данные. Пароли в приложении вводить не нужно.',
          'Sign in with MIREA once. AA ID connects your group and the data you can access. You do not need to enter a password in the app.',
        ),
      ),
      (
        tr(context, 'Посещаемость', 'Attendance'),
        tr(
          context,
          'Проверьте занятие, выберите людей и нажмите сканирование внизу. Сканируйте QR именно этого занятия. Серые аккаунты требуют повторного входа владельца.',
          'Check the class, select people, then tap Scan at the bottom. Scan that class’s QR code. Grey accounts need their owner to sign in again.',
        ),
      ),
      (
        tr(context, 'Расписание', 'Schedule'),
        tr(
          context,
          'Выберите раздел на панели навигации. В расписании выберите день или нажмите на аудиторию, чтобы открыть карту.',
          'Use the navigation dock to switch sections. Choose a day in Schedule or tap a room to open the map.',
        ),
      ),
      (
        tr(context, 'NFC-пропуска', 'NFC passes'),
        tr(
          context,
          'Быстрый проход по умолчанию использует ваш пропуск. Разблокируйте телефон у считывателя. Выбрать другой пропуск можно в настройках.',
          'Quick scan uses your own pass by default. Unlock your phone at the reader. Choose another pass in Settings.',
        ),
      ),
    ];
    return CampusScaffold(
      scrollBehind: true,
      appBar: CampusAppBar(
        title: _step == 0
            ? const Align(
                alignment: Alignment.centerLeft,
                child: CampusBrand(width: 64),
              )
            : Text(tr(context, 'Как пользоваться', 'How to use')),
        compact: _step == 0,
        automaticallyImplyLeading: false,
        actions: [
          CampusTextAction(
            label: tr(context, 'Пропустить', 'Skip'),
            onPressed: _finishing || _saving ? null : _finish,
          ),
        ],
      ),
      bottomNavigationBar: ColoredBox(
        color: context.appearance.background,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
            child: Wrap(
              alignment: _step == 0
                  ? WrapAlignment.end
                  : WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 8,
              children: [
                if (_step > 0)
                  CampusButton.text(
                    onPressed: _finishing || _saving
                        ? null
                        : () => _pages.previousPage(
                            duration: context.appearance.duration(context, 180),
                            curve: Curves.easeOutCubic,
                          ),
                    child: Text(tr(context, 'Назад', 'Back')),
                  ),
                CampusButton.filled(
                  onPressed: _finishing || _saving
                      ? null
                      : _step == steps.length - 1
                      ? _finish
                      : () => _pages.nextPage(
                          duration: context.appearance.duration(context, 180),
                          curve: Curves.easeOutCubic,
                        ),
                  child: Text(
                    _step == steps.length - 1
                        ? tr(context, 'Начать', 'Get started')
                        : tr(context, 'Далее', 'Continue'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: AmbientBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                child: Semantics(
                  liveRegion: true,
                  child: Row(
                    children: [
                      for (var i = 0; i < steps.length; i++)
                        Expanded(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            height: 5,
                            margin: const EdgeInsetsDirectional.only(end: 4),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                              color: i <= _step
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context)
                                        .colorScheme
                                        .surfaceContainerHighest,
                            ),
                          ),
                        ),
                      const SizedBox(width: 8),
                      CommonChip(label: '${_step + 1} / ${steps.length}'),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pages,
                  itemCount: steps.length,
                  onPageChanged: (index) => setState(() => _step = index),
                  itemBuilder: (context, i) => ListView(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                    children: [
                      DashboardCard(
                        radius: AppRadius.xl,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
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
                                  const [
                                    AppGlyphs.settings,
                                    AppGlyphs.key,
                                    AppGlyphs.qrCode,
                                    AppGlyphs.clock,
                                    AppGlyphs.devices,
                                  ][i],
                                  size: 44,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onPrimaryContainer,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            AaText(steps[i].$1, role: AaType.title),
                            const SizedBox(height: 8),
                            AaText(
                              steps[i].$2,
                              color: context.appearance.secondary,
                            ),
                          ],
                        ),
                      ),
                      if (i == 0) ...[
                        const SizedBox(height: 24),
                        DashboardCard(
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              SettingsChoiceRow<String?>(
                                key: const ValueKey('oobe-language'),
                                title: tr(
                                  context,
                                  'Язык приложения',
                                  'App language',
                                ),
                                value: _language,
                                options: {
                                  null: tr(
                                    context,
                                    'Как на телефоне',
                                    'Use phone language',
                                  ),
                                  ...languages,
                                },
                                onChanged: _saving ? null : _chooseLanguage,
                              ),
                              SettingsChoiceRow<AppThemeMode>(
                                key: const ValueKey('oobe-theme'),
                                title: tr(context, 'Тема', 'Theme'),
                                value: _theme,
                                options: {
                                  for (final mode in AppThemeMode.values)
                                    mode: _themeLabel(mode),
                                },
                                onChanged: _saving ? null : _chooseTheme,
                              ),
                              CampusListItem(
                                showDivider: false,
                                headline: tr(
                                  context,
                                  'Звуки интерфейса',
                                  'Interface sounds',
                                ),
                                onTap: _saving
                                    ? null
                                    : () => _setSounds(!_sounds),
                                trailing: CampusSwitch(
                                  label: tr(
                                    context,
                                    'Звуки интерфейса',
                                    'Interface sounds',
                                  ),
                                  value: _sounds,
                                  onChanged: _saving ? null : _setSounds,
                                ),
                              ),
                            ],
                          ),
                        ),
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
}
