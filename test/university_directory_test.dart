import 'dart:io';

import 'package:antiattendance/university_directory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test(
    'course search retains categories and pagination without opening links',
    () {
      final data = UniversityDirectory.decode(
        const DirectoryItem(DirectoryKind.search, 'math', ''),
        '''
 <div class="coursebox" data-courseid="123"><h3 class="coursename"><a href="https://invalid.example/">Applied <span>math</span></a></h3><div class="coursecat"><a>Science</a></div></div>
 <a class="page-link" href="?search=math&amp;page=1">2</a>''',
      );
      expect(data.rows.single.title, 'Applied math');
      expect(data.rows.single.subtitle, 'Science');
      expect(data.more, isTrue);
      final api = UniversityDirectory();
      addTearDown(api.close);
      expect(
        api.address(data.rows.single, 0).toString(),
        'https://online-edu.mirea.ru/course/info.php?id=123',
      );
    },
  );
  test(
    'handbook strips site navigation and serves saved text offline',
    () async {
      final dir = await Directory.systemTemp.createTemp('handbook_test');
      addTearDown(() => dir.delete(recursive: true));
      var online = true;
      final api = UniversityDirectory(
        cacheDirectory: () async => dir,
        client: MockClient((request) async {
          expect(request.headers.containsKey('authorization'), isFalse);
          expect(request.url.host, 'student.mirea.ru');
          if (!online) throw const SocketException('offline');
          return http.Response(
            '<div class="container g-pt-20 g-pb-20"><p>Details</p><p><a href="/help">Back</a></p><script>hidden</script></div>',
            200,
          );
        }),
      );
      addTearDown(api.close);
      const item = DirectoryItem(DirectoryKind.article, 'rating', 'Score');
      expect((await api.load(item)).paragraphs, ['Details']);
      online = false;
      final saved = await api.load(item);
      expect(saved.offline, isTrue);
      expect(saved.paragraphs, ['Details']);
    },
  );
  test('catalog rejects login pages instead of displaying them', () {
    expect(
      () => UniversityDirectory.decode(
        const DirectoryItem(DirectoryKind.catalog, '', ''),
        '<form>Sign in</form>',
      ),
      throwsFormatException,
    );
  });
}
