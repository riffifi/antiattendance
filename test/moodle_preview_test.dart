import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/campus_design.dart';
import 'package:antiattendance/frontend/material_controls.dart';
import 'package:antiattendance/moodle_report.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final (name, path) in [
      ('Geist', 'font/Geist[wght].ttf'),
      ('Roboto', 'font/Geist[wght].ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(name)..addFont(rootBundle.load(path))).load();
    }
  });
  testWidgets('course UI previews', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const course = 'Mathematical analysis';
    const host = 'https://online-edu.mirea.ru';
    final screens = <Widget>[
      MoodleOverview(
        courses: [
          for (final (i, name) in [
            course,
            'Foreign language',
            'Signal processing and measurement systems',
            'Applied physics',
          ].indexed)
            (
              title: name,
              grade: ['65.8', '39.6', '44.1', '—'][i],
              rank: ['3/25', '12/28', '7/30', ''][i],
              report: courseReportUri('${i + 1}'),
            ),
        ],
      ),
      MoodleGradebook(
        title: course,
        percent: 75.5,
        marks: [
          for (final (i, name) in [
            'Differential equations',
            'Calculus • Quiz 2',
            'Integral methods',
            'Limits and continuity',
          ].indexed)
            (
              name: name,
              grade: ['18', '13', '—', '16'][i],
              percentage: ['90%', '65%', '', '80%'][i],
              range: '0–20',
              feedback: i == 1
                  ? 'Review the chain rule before the next workshop.'
                  : '',
            ),
        ],
      ),
      CourseContents(
        title: course,
        sections: courseSections([
          [
            'Week 1 · Limits',
            '',
            '',
            [
              for (final (kind, title) in [
                ('forum', 'Announcements'),
                ('resource', 'Lecture slides.pdf'),
                ('assign', 'Problem set 1'),
                ('quiz', 'Checkpoint quiz'),
              ])
                [
                  title,
                  kind == 'assign' ? 'Due Friday, 18:00' : '',
                  '$host/mod/$kind/view.php?id=312',
                ],
            ],
          ],
          ['Week 2 · Derivatives', '', '', []],
          ['Week 3 · Integration', '', '', []],
        ]),
      ),
    ];
    for (final (i, screen) in screens.indexed) {
      final key = GlobalKey();
      final theme = AppTheme.build(
        i == 1 ? AppThemeMode.light : AppThemeMode.dark,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: theme.copyWith(
            textTheme: theme.textTheme.apply(fontFamily: 'Geist'),
            primaryTextTheme: theme.primaryTextTheme.apply(fontFamily: 'Geist'),
          ),
          home: RepaintBoundary(
            key: key,
            child: CampusScaffold(
              appBar: CampusAppBar(
                title: Text(
                  ['My courses', 'Grades · Moodle', 'Course content'][i],
                ),
                leading: const Icon(Icons.arrow_back_rounded),
                actions: const [
                  Icon(Icons.refresh_rounded),
                  SizedBox(width: 16),
                ],
              ),
              body: i == 0
                  ? screen
                  : Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                          child: AaSegments<bool>(
                            options: const [true, false],
                            value: i == 2,
                            labelFor: (c) => c ? 'Materials' : 'Grades',
                            onChanged: (_) {},
                          ),
                        ),
                        Expanded(child: screen),
                      ],
                    ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 2);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        final file = File('build/previews/course-$i.png');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(data!.buffer.asUint8List());
        image.dispose();
      });
    }
  });
}
