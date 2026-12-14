import 'package:material_ui/material_ui.dart';

import 'flclashx/frosted_surface.dart';
import 'flclashx/shape.dart';
import 'flclashx/surface.dart';

/// Groups one campus task and its related information on the dashboard.
class DashboardCard extends StatelessWidget {
  const DashboardCard({
    super.key,
    required this.child,
    this.radius = AppRadius.md,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
  });

  final Widget child;
  final BorderRadius radius;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final level = context.raisedSurfaceLevel;
    return FrostedSurface(
      color: level.colorOf(Theme.of(context).colorScheme),
      radius: radius,
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: SurfaceScope(
          level: level,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}
