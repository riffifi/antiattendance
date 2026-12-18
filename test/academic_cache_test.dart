import 'package:antiattendance/aa_id.dart';
import 'package:antiattendance/academic_cache.dart';
import 'package:antiattendance/pulse_api.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'server_contract_test.dart' show tokenGrant;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final cache = AcademicCache(Uri.parse('https://aa.example'));
  const student = (id: 's', label: 'Group');
  const rating = (
    score: 0.0,
    maximum: 120,
    perVisit: 1.25,
    potential: 2.5,
    control: 'Exam',
    period: '1 / 2',
    year: 'a',
    termPart: 'b',
    parts: <ScorePart>[(title: 'Visits', points: 0.0, limit: 20)],
    borders: <MarkBorder>[(label: '3', minimum: 40)],
  );
  SavedAcademic record(int n) => (
    student: student,
    term: (
      number: n,
      subjects: <SubjectRecord>[
        (title: 'Math', grades: ['4'], ratings: [rating], logs: <CourseLog>[]),
      ],
    ),
    current: 3,
    saved: DateTime(2026, 1, 1),
  );
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    AaId.reset();
    await AaId.acceptLogin(
      defaultAaIdUrl,
      AaIdSession.fromServer(tokenGrant()),
    );
  });
  tearDown(AaId.reset);
  test(
    'history isolation and eviction across students and registers',
    () async {
      final owner = cache.scope!;
      String key(String student, int journal, {String part = '1'}) =>
          VisitCache.journal(student, (
            discipline: 'd',
            year: '2026',
            part: part,
            journal: '$journal',
            label: 'Subject',
            counts: null,
          ));
      for (int i = 0; i < 49; i++) {
        await cache.saveVisits(owner, key('s', i), (lessons: [], types: []));
      }
      expect(await cache.journals(owner), hasLength(48));
      expect(await cache.visits(owner, key('s', 0)), isNull);
      expect(await cache.visits(owner, key('s', 48)), isNotNull);
      expect(await cache.visits(owner, key('s', 48, part: '2')), isNull);
      expect(await cache.visits(owner, key('other', 48)), isNull);
      final other = AcademicCache(Uri.parse('https://other.example'));
      expect(await other.visits(other.scope!, key('s', 48)), isNull);
      await AaId.acceptLogin(
        defaultAaIdUrl,
        AaIdSession.fromServer({...tokenGrant(), 'session_id': 'new'}),
      );
      await cache.saveVisits(owner, key('s', 48), (lessons: [], types: []));
      expect(await cache.journals(cache.scope!), isEmpty);
      expect(
        await const FlutterSecureStorage().containsKey(key: VisitCache.key),
        isFalse,
      );
    },
  );
  test('saved terms survive restart, retain decimal points and separate server and session', () async {
    final owner = cache.scope!;
    for (final n in [1, 3, 1]) {
      await cache.save(owner, record(n), [student]);
    }
    AaId.reset();
    await AaId.initialize();
    final list = await cache.load(owner);
    expect(list.map((v) => v.term.number), [1, 3]);
    final subject = list.first.term.subjects.single;
    expect(subject.grades, ['4']);
    expect(subject.ratings.single.parts, rating.parts);
    expect(subject.ratings.single.score, 0);
    expect(subject.ratings.single.perVisit, 1.25);
    expect(subject.ratings.single.borders, rating.borders);
    final other = AcademicCache(Uri.parse('https://another.example'));
    expect(await other.load(other.scope!), isEmpty);
    await AaId.acceptLogin(
      defaultAaIdUrl,
      AaIdSession.fromServer({...tokenGrant(), 'session_id': 'another'}),
    );
    expect(await cache.load(cache.scope!), isEmpty);
    await cache.save(owner, record(3), [student]);
    expect(await cache.load(owner), isEmpty);
    expect(
      await const FlutterSecureStorage().containsKey(key: 'academic_terms_v1'),
      isFalse,
    );
  });
}
