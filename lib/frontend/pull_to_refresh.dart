import 'package:antiattendance/frontend/typography.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_haptics.dart';
import '../l10n.dart';
import 'flclashx/frosted_surface.dart';
import 'flclashx/loading.dart';
import 'flclashx/shape.dart';

/// Flutter owns the gesture and refresh lifecycle; AA supplies the indicator.
class CampusRefresh extends StatefulWidget {
  const CampusRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
  });
  final RefreshCallback onRefresh;
  final Widget child;
  @override
  State<CampusRefresh> createState() => _CampusRefreshState();
}

class _CampusRefreshState extends State<CampusRefresh> {
  RefreshIndicatorStatus? _status;
  Timer? _hide;

  void _changed(RefreshIndicatorStatus? status) {
    if (!mounted || status == _status) return;
    _hide?.cancel();
    if (status == RefreshIndicatorStatus.armed && _status != status) {
      AppHaptics.selection();
    }
    setState(() => _status = status);
    if (status == RefreshIndicatorStatus.done ||
        status == RefreshIndicatorStatus.canceled) {
      _hide = Timer(
        context.appearance.motionReduced(context)
            ? Duration.zero
            : context.appearance.duration(context, 140),
        () => _changed(null),
      );
    }
  }

  Future<void> _refresh() async {
    // Flutter's noSpinner callback omits the refresh transition on this SDK.
    _changed(RefreshIndicatorStatus.refresh);
    await widget.onRefresh();
  }

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.appearance;
    final armed = _status == RefreshIndicatorStatus.armed;
    final refreshing =
        _status == RefreshIndicatorStatus.refresh ||
        _status == RefreshIndicatorStatus.snap ||
        _status == RefreshIndicatorStatus.done;
    final visible = armed || refreshing;
    final label = refreshing
        ? tr(context, 'Обновляем…', 'Refreshing…')
        : armed
        ? tr(context, 'Отпустите, чтобы обновить', 'Release to refresh')
        : tr(context, 'Потяните, чтобы обновить', 'Pull to refresh');
    final duration = t.motionReduced(context)
        ? Duration.zero
        : t.duration(context, 140);
    return Stack(
      children: [
        RefreshIndicator.noSpinner(
          onRefresh: _refresh,
          onStatusChange: _changed,
          semanticsLabel: tr(context, 'Обновить', 'Refresh'),
          elevation: 0,
          child: widget.child,
        ),
        if (visible)
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            left: 16,
            right: 16,
            child: IgnorePointer(
              child: Align(
                alignment: Alignment.topCenter,
                child: Semantics(
                  liveRegion: true,
                  label: label,
                  excludeSemantics: true,
                  child: FrostedSurface(
                    color: t.surface,
                    radius: AppRadius.full,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (refreshing)
                            CommonCircleLoading(size: 24, color: t.accentText)
                          else
                            AnimatedRotation(
                              turns: armed ? .5 : 0,
                              duration: duration,
                              child: Icon(
                                Icons.arrow_downward_rounded,
                                size: 24,
                                color: t.accentText,
                              ),
                            ),
                          const SizedBox(width: 8),
                          Flexible(child: AaText(label, role: AaType.caption)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
