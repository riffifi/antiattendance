import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:http/http.dart' as http;

import 'campus_location.dart';
import 'campus_map_data.dart';

typedef WalkingStep = ({
  String street,
  String turn,
  int meters,
  List<Offset> points,
});

class WalkingRoute {
  const WalkingRoute(this.meters, this.minutes, this.steps);
  final int meters, minutes;
  final List<WalkingStep> steps;

  static Future<WalkingRoute> load(
    http.Client client,
    CampusPosition origin,
    CampusMap campus,
  ) async {
    if (!origin.usable) throw const FormatException();
    final coordinates =
        '${origin.longitude.toStringAsFixed(5)},${origin.latitude.toStringAsFixed(5)};${campus.longitude},${campus.latitude}';
    final uri = Uri.https(
      'routing.openstreetmap.de',
      '/routed-foot/route/v1/driving/$coordinates',
      {'steps': 'true', 'overview': 'false', 'geometries': 'geojson'},
    );
    final request = http.Request('GET', uri)
      ..followRedirects = false
      ..headers['User-Agent'] = 'AntiAttendance/1.0 (org.ytc.antiattendance)';
    final response = await client
        .send(request)
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) throw const FormatException();
    final data = await response.stream.bytesToString().timeout(
      const Duration(seconds: 15),
    );
    return parse(jsonDecode(data) as Map<String, dynamic>);
  }

  static WalkingRoute parse(Map<String, dynamic> data) {
    if (data['code'] != 'Ok') throw const FormatException();
    final route = data['routes'][0];
    final steps = <WalkingStep>[];
    for (final step in route['legs'][0]['steps']) {
      final maneuver = step['maneuver'];
      final points = <Offset>[];
      for (final point in step['geometry']['coordinates']) {
        final lat = (point[1] as num).toDouble() * math.pi / 180;
        points.add(
          Offset(
            (point[0] as num).toDouble() * math.pi / 180,
            -math.log(math.tan(math.pi / 4 + lat / 2)),
          ),
        );
      }
      if (points.isEmpty) throw const FormatException();
      steps.add((
        street: step['name'] as String,
        turn: switch (maneuver['type']) {
          'arrive' => 'arrive',
          'depart' => 'depart',
          _ => maneuver['modifier'] as String? ?? 'straight',
        },
        meters: (step['distance'] as num).round(),
        points: points,
      ));
    }
    if (steps.isEmpty) throw const FormatException();
    return WalkingRoute(
      (route['distance'] as num).round(),
      ((route['duration'] as num) / 60).ceil(),
      steps,
    );
  }
}
