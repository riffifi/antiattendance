import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'campus_design.dart';
import 'frontend/dashboard_card.dart';
import 'frontend/page_layout.dart';
import 'l10n.dart';
import 'maps/campus_location.dart';
import 'maps/campus_map_data.dart';
import 'maps/walking_route.dart';

class WalkingPage extends StatefulWidget {
  const WalkingPage({super.key, required this.campus, required this.location});
  final CampusMap campus;
  final CampusLocationService location;
  @override
  State<WalkingPage> createState() => _WalkingPageState();
}

class _WalkingPageState extends State<WalkingPage> {
  final _client = http.Client();
  WalkingRoute? _route;
  int _selected = 0;
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _client.close();
    super.dispose();
  }

  Future<void> _routeFromHere() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final origin = await widget.location.locate();
      if (!mounted) return;
      final route = await WalkingRoute.load(_client, origin, widget.campus);
      if (mounted) {
        setState(() {
          _route = route;
          _selected = 0;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is CampusLocationException
              ? tr(
                  context,
                  'Не удалось определить местоположение.',
                  'Could not determine your location.',
                )
              : tr(
                  context,
                  'Не удалось построить пеший маршрут.',
                  'Could not find a walking route.',
                ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final route = _route;
    final colors = Theme.of(context).colorScheme;
    return CampusScaffold(
      scrollBehind: true,
      appBar: CampusAppBar(
        title: Text(
          tr(context, 'Как добраться до кампуса', 'Directions to campus'),
        ),
      ),
      body: CampusPageBody(
        child: TopBarScroll(
          builder: (inset) => ListView(
            padding: inset + AaPageLayout.insets(context),
            children: [
              DashboardCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      widget.campus.title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    SelectableText(widget.campus.address),
                    const SizedBox(height: 14),
                    if (route != null) ...[
                      Text(
                        trf(context, '{min} мин · {m} м', '{min} min · {m} m', {
                          'min': route.minutes,
                          'm': route.meters,
                        }),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      ExcludeSemantics(
                        child: CustomPaint(
                          size: const Size(double.infinity, 186),
                          painter: _PathPainter(route, _selected, colors),
                        ),
                      ),
                      Text(
                        '© OpenStreetMap contributors · OSRM',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ] else
                      Text(
                        tr(
                          context,
                          'Для пешего маршрута отправим координаты старта и кампуса в routing.openstreetmap.de.',
                          'Walking directions send your start and campus coordinates to routing.openstreetmap.de.',
                        ),
                      ),
                    if (_error != null)
                      Text(_error!, style: TextStyle(color: colors.error)),
                    const SizedBox(height: 12),
                    if (_busy)
                      const CampusProgress.compact()
                    else
                      CampusButton.filled(
                        onPressed: _routeFromHere,
                        child: Text(
                          tr(context, 'Пешком отсюда', 'Walk from here'),
                        ),
                      ),
                  ],
                ),
              ),
              if (route != null) ...[
                const SizedBox(height: 12),
                DashboardCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final (index, step) in route.steps.indexed)
                        CampusListItem(
                          headline: switch (step.turn) {
                            'arrive' => widget.campus.shortTitle,
                            'depart' => tr(
                              context,
                              'Начало маршрута',
                              'Start walking',
                            ),
                            'uturn' => tr(
                              context,
                              'Развернитесь',
                              'Turn around',
                            ),
                            _ when step.turn.contains('left') => tr(
                              context,
                              'Налево',
                              'Turn left',
                            ),
                            _ when step.turn.contains('right') => tr(
                              context,
                              'Направо',
                              'Turn right',
                            ),
                            _ => tr(context, 'Прямо', 'Continue straight'),
                          },
                          supportingText: [
                            if (step.street.isNotEmpty) step.street,
                            if (step.meters > 0) '${step.meters} m',
                          ].join(' · '),
                          selected: index == _selected,
                          onTap: () => setState(() => _selected = index),
                          showDivider: index + 1 < route.steps.length,
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PathPainter extends CustomPainter {
  _PathPainter(this.route, this.selected, this.colors);
  final WalkingRoute route;
  final int selected;
  final ColorScheme colors;
  @override
  void paint(Canvas canvas, Size size) {
    final points = route.steps.expand((s) => s.points);
    final bounds = points.fold(
      Rect.fromPoints(points.first, points.first),
      (rect, p) => rect.expandToInclude(Rect.fromPoints(p, p)),
    );
    final scale = math.min(
      (size.width - 36) / math.max(bounds.width, 1e-10),
      (size.height - 36) / math.max(bounds.height, 1e-10),
    );
    Offset project(Offset p) =>
        size.center(Offset.zero) + (p - bounds.center) * scale;
    final paint = Paint()
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..color = colors.outlineVariant;
    canvas.drawPath(
      Path()..addPolygon(points.map(project).toList(), false),
      paint,
    );
    paint.color = colors.primary;
    canvas.drawPath(
      Path()
        ..addPolygon(route.steps[selected].points.map(project).toList(), false),
      paint,
    );
    paint.style = PaintingStyle.fill;
    canvas.drawCircle(
      project(points.first),
      6,
      paint..color = colors.onSurface,
    );
    canvas.drawCircle(project(points.last), 7, paint..color = colors.primary);
  }

  @override
  bool shouldRepaint(_PathPainter old) =>
      route != old.route || selected != old.selected || colors != old.colors;
}
