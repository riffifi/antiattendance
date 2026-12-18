part of 'academic_cache.dart';

typedef SavedVisits = ({VisitHistory history, DateTime saved});

extension VisitCache on AcademicCache {
  static const key = 'academic_visits_v1';
  static String journal(String student, CourseLog log) => sha256
      .convert(
        utf8.encode(
          jsonEncode([
            student,
            log.discipline,
            log.year,
            log.part,
            log.journal,
          ]),
        ),
      )
      .toString();

  Future<Map<String, dynamic>> _readVisits(String owner) async {
    try {
      final raw = await AcademicCache._storage
          .read(key: key)
          .timeout(const Duration(seconds: 1));
      if (raw == null || raw.length > 1800000 || scope != owner) return {};
      final data = jsonDecode(raw);
      if (data['owner'] != owner) return {};
      return data['logs'] as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  Future<Set<String>> journals(String owner) async =>
      (await _readVisits(owner)).keys.toSet();

  Future<void> saveVisits(String owner, String id, VisitHistory history) =>
      AcademicCache._queue(() async {
        final records = await _readVisits(owner);
        if (scope != owner) return;
        records.remove(id);
        records[id] = {
          'saved': DateTime.now().toUtc().toIso8601String(),
          'types': [
            for (final t in history.types)
              {
                'label': t.label,
                'present': t.counts.present,
                'total': t.counts.total,
                'excused': t.counts.excused,
              },
          ],
          'lessons': [
            for (final l in history.lessons)
              {
                'type': l.type,
                'start': l.start?.toIso8601String(),
                'end': l.end?.toIso8601String(),
                'status': l.status.name,
                'online': l.online,
                'module': l.module,
                'author': l.author,
                'marked': l.markedLesson?.toIso8601String(),
                'teacher': l.teacher,
                'location': l.location,
                'discipline': l.discipline,
                'subgroups': l.subgroups,
                'score': l.score,
              },
          ],
        };
        while (records.length > 48) {
          records.remove(records.keys.first);
        }
        while (records.isNotEmpty) {
          final value = jsonEncode({'owner': owner, 'logs': records});
          if (value.length <= 1800000) {
            await AcademicCache._storage.write(key: key, value: value);
            return;
          }
          records.remove(records.keys.first);
        }
      });

  Future<SavedVisits?> visits(String owner, String id) async {
    final row = (await _readVisits(owner))[id];
    if (row == null || scope != owner) return null;
    DateTime? date(String? s) => s == null ? null : DateTime.parse(s);
    try {
      return (
        saved: DateTime.parse(row['saved']).toLocal(),
        history: (
          types: <({String label, VisitCounts counts})>[
            for (final t in row['types'])
              (
                label: t['label'] as String,
                counts: (
                  present: t['present'] as int,
                  total: t['total'] as int,
                  excused: t['excused'] as int,
                ),
              ),
          ],
          lessons: <ClassVisit>[
            for (final l in row['lessons'])
              (
                id: '',
                course: null,
                type: l['type'] as String,
                start: date(l['start']),
                end: date(l['end']),
                status: VisitStatus.values.byName(l['status']),
                online: l['online'] as bool,
                module: l['module'] as String,
                author: l['author'] as String,
                markedLesson: date(l['marked']),
                teacher: l['teacher'] as String,
                location: l['location'] as String,
                discipline: l['discipline'] as String,
                subgroups: List<int>.from(l['subgroups']),
                score: (l['score'] as num?)?.toDouble(),
              ),
          ],
        ),
      );
    } catch (_) {
      return null;
    }
  }
}
