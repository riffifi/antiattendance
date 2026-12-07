import 'dart:async';

import 'package:antiattendance/app_haptics.dart';
import 'package:antiattendance/app_settings.dart';
import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/app_tutorial.dart';
import 'package:antiattendance/campus_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'server_workspace_test.dart' show settleNetwork;

class _DelayedSounds extends AppSettingsStore {
  final initialSounds = Completer<bool>();
  bool? saved;
  @override
  Future<bool> interfaceSounds() => initialSounds.future;
  @override
  Future<void> saveInterfaceSounds(bool value) async => saved = value;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  tearDown(() => AppHaptics.soundsEnabled = true);

  testWidgets('late sound read cannot overwrite a new setup choice', (
    tester,
  ) async {
    final store = _DelayedSounds();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(AppThemeMode.light),
        home: AppTutorial(settings: store, onComplete: () async {}),
      ),
    );
    tester.widget<CampusSwitch>(find.byType(CampusSwitch)).onChanged!(false);
    await tester.pump();
    store.initialSounds.complete(true);
    await tester.pump();
    expect(store.saved, false);
    expect(tester.widget<CampusSwitch>(find.byType(CampusSwitch)).value, false);
  });

  testWidgets('setup completion remains locked during route dismissal', (
    tester,
  ) async {
    var completed = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(AppThemeMode.light),
        home: AppTutorial(
          onComplete: () async {
            completed++;
          },
        ),
      ),
    );
    final skip = tester.widget<CampusTextAction>(
      find.byType(CampusTextAction).first,
    );
    skip.onPressed!();
    skip.onPressed!();
    await tester.pump();
    expect(completed, 1);
    expect(
      tester
          .widget<CampusTextAction>(find.byType(CampusTextAction).first)
          .onPressed,
      isNull,
    );
  });

  testWidgets(
    'welcome language, appearance and sounds persist and update immediately',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = AppSettingsStore();
      var mode = AppThemeMode.light;
      String? language;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, update) => MaterialApp(
            locale: Locale(language ?? 'en'),
            supportedLocales: const [Locale('en'), Locale('ru')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: AppTheme.build(mode),
            home: AppTutorial(
              settings: store,
              themeMode: mode,
              language: language,
              onThemeModeChanged: (value) => update(() => mode = value),
              onLanguageChanged: (value) => update(() => language = value),
              onComplete: () async {},
            ),
          ),
        ),
      );
      await settleNetwork(tester);
      final theme = find.byKey(const ValueKey('oobe-theme'));
      await tester.ensureVisible(theme);
      await tester.pumpAndSettle();
      await tester.tap(theme);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dark'));
      await settleNetwork(tester);
      expect(mode, AppThemeMode.dark);
      expect(await store.loadThemeMode(), AppThemeMode.dark);
      final lang = find.byKey(const ValueKey('oobe-language'));
      await tester.ensureVisible(lang);
      await tester.pumpAndSettle();
      await tester.tap(lang);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Русский'));
      await settleNetwork(tester);
      expect(language, 'ru');
      expect(await store.loadLanguage(), 'ru');
      tester.widget<CampusSwitch>(find.byType(CampusSwitch)).onChanged!(false);
      await settleNetwork(tester);
      expect(await store.interfaceSounds(), isFalse);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
}
