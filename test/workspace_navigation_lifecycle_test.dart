import 'package:antiattendance/screen_navigation.dart';
import 'package:antiattendance/aa_id.dart';
import 'package:antiattendance/aa_id_page.dart';
import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/app_settings.dart';
import 'package:antiattendance/server_workspace.dart';
import 'package:antiattendance/server_sessions.dart';
import 'package:antiattendance/schedule_storage_page.dart';
import 'package:antiattendance/theme_crossfade.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';

import 'server_workspace_test.dart' show stateFixture, settleNetwork;
import 'server_contract_test.dart' show nativeSnapshot, response, tokenGrant;

void main() {
  testWidgets(
    'offline storage remains visible when pushed from the production pivot shell',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        'navigation_order_v1': '3,8,0,2',
      });
      AaId.reset();
      await AaId.acceptLogin(
        'https://aa.example/id',
        AaIdSession.fromServer(tokenGrant()),
      );
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = SessionServerClient(
        'https://aa.example',
        client: MockClient(
          (r) async => response(switch (r.url.path) {
            '/api/accounts' => nativeSnapshot(),
            '/site/state' => stateFixture(),
            '/site/schedule' => {'days': []},
            '/api/me/pass' => {'people': [], 'requests': []},
            '/api/me/passes' => {'passes': [], 'requests': []},
            _ => <String, dynamic>{},
          }),
        ),
      );
      addTearDown(client.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(AppThemeMode.amoled),
          builder: (context, child) =>
              ThemeCrossfade(mode: AppThemeMode.amoled, child: child!),
          home: AaIdGate(
            child: ServerWorkspace(
              client: client,
              settings: AppSettingsStore(),
              themeMode: AppThemeMode.amoled,
              onLanguageChanged: (_) {},
              onThemeModeChanged: (_) {},
            ),
          ),
        ),
      );
      await settleNetwork(tester);
      tester
          .widget<ScreenNavigation>(find.byType(ScreenNavigation))
          .onSelected(3);
      await settleNetwork(tester);
      await tester.tap(find.text('Schedule'));
      await settleNetwork(tester);
      final nav = tester.widget<ScreenNavigation>(
        find.byType(ScreenNavigation),
      );
      expect(nav.selectedIndex, 1);
      expect(nav.order, [3, 8, 0, 2]);
      await tester.tap(find.byType(BackButton));
      await settleNetwork(tester);
      await tester.tap(find.byTooltip("Settings"));
      await settleNetwork(tester);
      final scroll = find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .last;
      await tester.scrollUntilVisible(
        find.text('Offline schedules'),
        180,
        scrollable: scroll,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Offline schedules'));
      await settleNetwork(tester);
      expect(find.byType(ScheduleStoragePage), findsOneWidget);
      expect(find.text('Clear saved schedules').hitTestable(), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Clear saved schedules').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pageBack();
      await settleNetwork(tester);
      await tester.pageBack();
      await settleNetwork(tester);
      expect(
        tester
            .widget<ScreenNavigation>(find.byType(ScreenNavigation))
            .selectedIndex,
        3,
      );
    },
  );
}
