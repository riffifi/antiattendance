import 'package:material_ui/material_ui.dart';

class AmbientBackground extends StatelessWidget {
  const AmbientBackground({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(seconds: 8),
      curve: Curves.easeInOut,
      child: child,
      builder: (context, t, content) => Stack(
        fit: StackFit.expand,
        children: [
          for (final reverse in [false, true])
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: reverse
                        ? Alignment(.84, -.65 + t * .3)
                        : Alignment(-.9, .55 - t * .5),
                    radius: .91,
                    colors: [
                      colors.primary.withValues(
                        alpha: reverse ? .18 - .1 * t : .06 + .12 * t,
                      ),
                      colors.primary.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          content!,
        ],
      ),
    );
  }
}
