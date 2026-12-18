import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:crypto/crypto.dart';

import 'aa_id.dart';
import 'pulse_api.dart';
part 'visit_cache.dart';

typedef SavedAcademic = ({
  StudentRecord student,
  StudyTerm term,
  int current,
  DateTime saved,
});

/// Stores only rendered academic records, never raw replies or login material.
class AcademicCache {
  AcademicCache(this.server);
  final Uri server;
  static const _storage = FlutterSecureStorage();
  static const _key = 'academic_terms_v1';
  static Future<void>? _writes;
  String? get scope {
    final account = AaId.session;
    if (account == null || !account.linked) return null;
    return sha256
        .convert(
          utf8.encode(
            jsonEncode([
              AaId.url,
              server.toString(),
              account.userId,
              account.sessionId,
            ]),
          ),
        )
        .toString();
  }

  static Future<void> _queue(Future<void> Function() work) {
    final task = (_writes ?? Future<void>.value())
        .then((_) => work())
        .catchError((Object _) {});
    _writes = task;
    return task.whenComplete(() {
      if (identical(_writes, task)) _writes = null;
    });
  }

  static Future<void> clear() => _queue(() async {
    await Future.wait([
      _storage.delete(key: _key),
      _storage.delete(key: VisitCache.key),
    ]);
  });

  Future<List<SavedAcademic>> load(String owner) async {
    try {
      final raw = await _storage
          .read(key: _key)
          .timeout(const Duration(seconds: 1));
      if (raw == null || raw.length > 1500000 || scope != owner) return [];
      final data = jsonDecode(raw);
      if (data['owner'] != owner) return [];
      return [for (final row in data['terms']) _decode(row)];
    } catch (_) {
      return [];
    }
  }

  Future<void> save(
    String owner,
    SavedAcademic entry,
    List<StudentRecord> allowed,
  ) => _queue(() async {
    final previous = await load(owner);
    if (scope != owner) return;
    final records = [
      entry,
      for (final old in previous)
        if (allowed.any((s) => s.id == old.student.id) &&
            (old.student.id != entry.student.id ||
                old.term.number != entry.term.number))
          old,
    ];
    final rows = records.take(24).map(_encode).toList();
    while (rows.isNotEmpty) {
      final value = jsonEncode({'owner': owner, 'terms': rows});
      if (value.length <= 1500000) {
        await _storage.write(key: _key, value: value);
        return;
      }
      rows.removeLast();
    }
  });

  Map<String, dynamic> _encode(SavedAcademic v) => {
    'student': v.student.id,
    'label': v.student.label,
    'current': v.current,
    'saved': v.saved.toUtc().toIso8601String(),
    'number': v.term.number,
    'subjects': [
      for (final s in v.term.subjects)
        {
          'title': s.title,
          'grades': s.grades,
          'logs': [
            for (final l in s.logs)
              {
                'discipline': l.discipline,
                'year': l.year,
                'part': l.part,
                'journal': l.journal,
                'label': l.label,
                if (l.counts case final c?)
                  'counts': {
                    'present': c.present,
                    'excused': c.excused,
                    'total': c.total,
                  },
              },
          ],
          'ratings': [
            for (final r in s.ratings)
              {
                'score': r.score,
                'maximum': r.maximum,
                'perVisit': r.perVisit,
                'potential': r.potential,
                'control': r.control,
                'period': r.period,
                'year': r.year,
                'termPart': r.termPart,
                'parts': [
                  for (final p in r.parts)
                    {'title': p.title, 'points': p.points, 'limit': p.limit},
                ],
                'borders': [
                  for (final b in r.borders)
                    {'label': b.label, 'minimum': b.minimum},
                ],
              },
          ],
        },
    ],
  };
  SavedAcademic _decode(dynamic v) => (
    student: (id: v['student'] as String, label: v['label'] as String),
    current: v['current'] as int,
    saved: DateTime.parse(v['saved']).toLocal(),
    term: (
      number: v['number'] as int,
      subjects: <SubjectRecord>[
        for (final s in v['subjects'])
          (
            title: s['title'] as String,
            grades: List<String>.from(s['grades']),
            logs: <CourseLog>[
              for (final l in s['logs'])
                (
                  discipline: l['discipline'] as String,
                  year: l['year'] as String,
                  part: l['part'] as String,
                  journal: l['journal'] as String,
                  label: l['label'] as String,
                  counts: l['counts'] == null
                      ? null
                      : (
                          present: l['counts']['present'] as int,
                          excused: l['counts']['excused'] as int,
                          total: l['counts']['total'] as int,
                        ),
                ),
            ],
            ratings: <Rating>[
              for (final r in s['ratings'])
                (
                  score: r['score'] as double,
                  maximum: r['maximum'] as int,
                  perVisit: r['perVisit'] as double,
                  potential: r['potential'] as double,
                  control: r['control'] as String,
                  period: r['period'] as String,
                  year: r['year'] as String,
                  termPart: r['termPart'] as String,
                  parts: <ScorePart>[
                    for (final p in r['parts'])
                      (
                        title: p['title'] as String,
                        points: p['points'] as double,
                        limit: p['limit'] as int,
                      ),
                  ],
                  borders: <MarkBorder>[
                    for (final b in r['borders'])
                      (
                        label: b['label'] as String,
                        minimum: b['minimum'] as int,
                      ),
                  ],
                ),
            ],
          ),
      ],
    ),
  );
}
