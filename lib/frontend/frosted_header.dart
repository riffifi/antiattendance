import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Filter just the toolbar footprint. A continuous alpha mask fades the
/// blur into the page without filtering the toolbar controls themselves.
class FrostedHeader extends StatelessWidget {
  const FrostedHeader({super.key});
  static Widget _blur(double sigma) => ClipRect(
    child: BackdropFilter(
      filter: ui.ImageFilter.blur(
        sigmaX: sigma,
        sigmaY: sigma,
        tileMode: ui.TileMode.clamp,
      ),
      // Mask the filtered layer itself. An outer ShaderMask isolates it
      // from the page pixels that the filter needs to sample.
      child: const DecoratedBox(
        decoration: BoxDecoration(
          backgroundBlendMode: BlendMode.dstIn,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.black,
              Colors.black,
              Color(0xe6000000),
              Color(0x80000000),
              Color(0x18000000),
              Colors.transparent,
            ],
            stops: [0, .43, .58, .76, .93, 1],
          ),
        ),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).scaffoldBackgroundColor;
    final contrast = MediaQuery.highContrastOf(context);
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          _blur(17),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  base.withValues(alpha: contrast ? 1 : .72),
                  base.withValues(alpha: contrast ? .96 : .48),
                  base.withValues(alpha: contrast ? .86 : .29),
                  base.withValues(alpha: 0),
                ],
                stops: const [0, .48, .76, 1],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Keep the status bar and toolbar inset inside the scrolling content.
class TopBarScroll extends StatefulWidget {
  const TopBarScroll({super.key, required this.builder});
  final Widget Function(EdgeInsets inset) builder;
  @override
  State<TopBarScroll> createState() => _TopBarScrollState();
}

class _TopBarScrollState extends State<TopBarScroll> {
  final controller = _HeaderController();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).top;
    controller.inset = inset;
    return PrimaryScrollController(
      controller: controller,
      child: MediaQuery.removePadding(
        context: context,
        removeTop: true,
        child: widget.builder(EdgeInsets.only(top: inset)),
      ),
    );
  }
}

class _HeaderController extends ScrollController {
  double inset = 0;
  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _HeaderPosition(
    physics: physics,
    context: context,
    oldPosition: oldPosition,
    controller: this,
  );
}

class _HeaderPosition extends ScrollPositionWithSingleContext {
  _HeaderPosition({
    required super.physics,
    required super.context,
    super.oldPosition,
    required this.controller,
  });
  final _HeaderController controller;
  // A normal viewport aligns focused rows with the top of the display.
  // Reserve the fixed header when revealing a field or accessibility target.
  @override
  Future<void> ensureVisible(
    RenderObject object, {
    double alignment = 0,
    Duration duration = Duration.zero,
    Curve curve = Curves.ease,
    ScrollPositionAlignmentPolicy alignmentPolicy =
        ScrollPositionAlignmentPolicy.explicit,
    RenderObject? targetRenderObject,
  }) {
    final spare = viewportDimension - object.paintBounds.height;
    if (spare > 0 &&
        alignmentPolicy == ScrollPositionAlignmentPolicy.explicit) {
      final start = (controller.inset / spare).clamp(0.0, 1.0);
      alignment = start + (1 - start) * alignment;
    }
    return super.ensureVisible(
      object,
      alignment: alignment,
      duration: duration,
      curve: curve,
      alignmentPolicy: alignmentPolicy,
      targetRenderObject: targetRenderObject,
    );
  }
}
