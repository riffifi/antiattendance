import 'package:antiattendance/maps/walking_route.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('walking directions retain ordered leg geometry and distances', () {
    final route = WalkingRoute.parse({
      'code': 'Ok',
      'routes': [
        {
          'distance': 165.1,
          'duration': 121,
          'legs': [
            {
              'steps': [
                for (final turn in ['depart', 'turn', 'arrive'])
                  {
                    'name': 'Campus',
                    'distance': 55,
                    'maneuver': {'type': turn, 'modifier': 'left'},
                    'geometry': {
                      'coordinates': [
                        [37.48, 55.67],
                        [37.481, 55.671],
                      ],
                    },
                  },
              ],
            },
          ],
        },
      ],
    });
    expect(route.minutes, 3);
    expect(route.meters, 165);
    expect(route.steps.map((s) => s.turn), ['depart', 'left', 'arrive']);
    expect(
      route.steps.first.points.first.dy,
      greaterThan(route.steps.first.points.last.dy),
    );
    expect(
      () => WalkingRoute.parse({'code': 'NoRoute'}),
      throwsFormatException,
    );
  });
}
