import 'package:antiattendance/app_theme.dart';
import 'package:antiattendance/campus_design.dart';
import 'package:antiattendance/moodle_report.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const base = 'https://online-edu.mirea.ru';
  final source = Uri.parse('$base/mod/forum/view.php?id=17');
  final raw = {
    'topics': [
      [
        '$base/mod/forum/discuss.php?d=23&x=ignore#p33',
        'Exam results',
        'Tutor',
        'Monday',
        '2',
      ],
      ['$base/mod/forum/discuss.php?d=24', 'Assignment', 'Staff', '', '0'],
      [
        'https://other.example/mod/forum/discuss.php?d=77',
        'External',
        '',
        '',
        '',
      ],
      ['$base/mod/forum/post.php?d=77', 'Wrong route', '', '', ''],
    ],
    'posts': [],
    'pages': [
      '$source&page=1',
      '$source&p=2',
      '$base/mod/forum/view.php?id=18&page=4',
    ],
  };
  test('course forums only open canonical discussions and paginate within the same forum', () {
    final data = forumPage(raw, source);
    expect(data.topics, hasLength(2));
    expect(
      data.topics.first.uri.toString(),
      '$base/mod/forum/discuss.php?d=23',
    );
    expect(data.topics.last.replies, '0');
    expect(data.pages, {1, 2});
    expect(() => forumPage(null, source), throwsFormatException);
    final section = courseSections([
      [
        'Week',
        '',
        '',
        [
          ['Announcements', '', source.toString()],
        ],
      ],
    ]);
    expect(section.single.items.single.link, source);
  });
  test('files stay attached to their own replies', () {
    final data = forumPage({
      'topics': [],
      'pages': [],
      'posts': [
        ['Exam', 'Teacher', 'Read this', []],
        [
          'Reply',
          'Student',
          'File',
          ['$base/pluginfile.php/33/mod_forum/attachment/6/notes.pdf'],
        ],
      ],
    }, source);
    expect(data.posts.first.files, isEmpty);
    expect(data.posts.last.files.single.pathSegments.last, 'notes.pdf');
  });
  testWidgets('large-text forum supports filtering and page navigation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    int? next;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: CampusScaffold(
          scrollBehind: true,
          appBar: const CampusAppBar(title: Text('Forum')),
          body: MoodleForum(
            data: forumPage(raw, source),
            title: 'Announcements',
            page: 0,
            onPage: (p) => next = p,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Exam results'), findsOneWidget);
    await tester.enterText(find.byType(EditableText), 'staff');
    await tester.pumpAndSettle();
    expect(find.text('Exam results'), findsNothing);
    expect(find.text('Assignment'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Next page'));
    await tester.tap(find.byTooltip('Next page'));
    await tester.pumpAndSettle();
    expect(next, 1);
    expect(tester.takeException(), isNull);
  });
}
