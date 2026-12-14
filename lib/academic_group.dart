part of 'pulse_api.dart';

typedef StudyGroup = ({String id, String name, String number});
typedef GroupInfo = ({
  String program,
  List<String> departments,
  String curator,
  String head,
  String office,
  List<String>? students,
});

const _groups = '/rtu_tc.student.api.AcademicGroupService';

extension AcademicGroups on PulseApi {
  Future<List<StudyGroup>> studyGroups(String cookie) async {
    final human = await _currentHuman(cookie);
    final data = await _inboxCall(
      cookie,
      '$_groups/GetRelevantAcademicGroupsOfHuman',
      _field(1, utf8.encode(human)),
    );
    return {
      for (final row in data.all(1))
        if (row.text(1).isNotEmpty)
          row.text(1): (
            id: row.text(1),
            name: row.text(2),
            number: row.text(3),
          ),
    }.values.toList();
  }

  Future<GroupInfo> groupInfo(String cookie, StudyGroup group) async {
    if (group.id.isEmpty) throw const FormatException();
    final data = await _inboxCall(
      cookie,
      '$_groups/GetAcademicGroupInfo',
      _field(1, utf8.encode(group.id)),
    );
    if (data.text(1) != group.id) throw const FormatException();
    String join(List<String> values, [String separator = ' ']) =>
        values.where((v) => v.isNotEmpty).join(separator);
    String person(Uint8List row) =>
        join([row.text(3), row.text(2), row.one(4).text(1)]);
    String contact(Uint8List row) => join([
      person(row.one(1)),
      row.one(2).text(1),
      row.one(3).text(1),
    ], '\n');
    final program = data.one(5), office = data.one(9).one(2);
    return (
      program: join([program.one(3).text(1), program.text(2)], ' · '),
      departments: {
        for (final key in [11, 6, 10])
          if (data.one(key).text(2).isNotEmpty) data.one(key).text(2),
      }.toList(),
      curator: contact(data.one(4)),
      head: contact(data.one(9).one(1)),
      office: join([office.one(1).text(1), office.one(2).text(1)], '\n'),
      students: data.all(7).isEmpty
          ? null
          : (data
                .one(7)
                .all(1)
                .map((s) => person(s.one(4)))
                .where((s) => s.isNotEmpty)
                .toList()
              ..sort()),
    );
  }
}
