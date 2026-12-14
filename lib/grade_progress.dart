import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'pulse_api.dart';

String _points(num value) =>
    value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
const _palette = [
  Color(0xff9254d9),
  Color(0xff267be9),
  Color(0xff42ad59),
  Color(0xffed5084),
  Color(0xffe39932),
  Color(0xff17aaa9),
];

class GradeProgress extends StatelessWidget {
  const GradeProgress({
    super.key,
    required this.rating,
    this.expanded = false,
    this.official = false,
  });
  final Rating rating;
  final bool expanded, official;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    final score = rating.score;
    final reached = rating.borders.where((b) => b.minimum <= score).lastOrNull;
    final next = rating.borders.where((b) => b.minimum > score).firstOrNull;
    Widget badge(String text, Color fill, Color ink) => DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Text(
          text,
          style: theme.textTheme.labelMedium?.copyWith(
            color: ink,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (rating.control.isNotEmpty)
              badge(
                rating.control,
                colors.primaryContainer,
                colors.onPrimaryContainer,
              ),
            if (rating.period.isNotEmpty)
              badge(
                rating.period,
                colors.surfaceContainerHighest,
                colors.onSurface,
              ),
            if (!official && reached != null && reached.minimum > 0)
              badge(
                '${tr(context, "Прогноз", "Forecast")} · ${reached.label}',
                colors.secondaryContainer,
                colors.onSecondaryContainer,
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          children: [
            Text(
              _points(score),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (rating.maximum > 0)
              Text(
                '/ ${rating.maximum}',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
          ],
        ),
        if (rating.maximum > 0) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: expanded ? 24 : 16,
            child: CustomPaint(painter: _ScoreBar(rating, colors)),
          ),
          const SizedBox(height: 10),
        ],
        if (!official)
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              if (next != null)
                Text(
                  '${tr(context, "До оценки", "To reach")} ${next.label}   +${_points(next.minimum - score)}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colors.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              if (rating.perVisit > 0)
                Text(
                  '+${_points(rating.perVisit)} ${tr(context, "за посещение", "per visit")}',
                  style: theme.textTheme.labelLarge,
                ),
            ],
          ),
        if (expanded) ...[
          if (rating.borders.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final border in rating.borders)
                    if (border.minimum > 0)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: border.minimum <= score
                              ? colors.primaryContainer
                              : colors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${border.minimum}',
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: border.minimum <= score
                                      ? colors.onPrimaryContainer
                                      : colors.onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Icon(
                                Icons.arrow_forward_rounded,
                                size: 18,
                                color: border.minimum <= score
                                    ? colors.onPrimaryContainer
                                    : colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                border.label,
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: border.minimum <= score
                                      ? colors.onPrimaryContainer
                                      : colors.onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                ],
              ),
            ),
          for (final (i, part) in rating.parts.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Column(
                children: [
                  Row(
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: _palette[i % _palette.length],
                          shape: BoxShape.circle,
                        ),
                        child: const SizedBox.square(dimension: 10),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(part.title)),
                      const SizedBox(width: 8),
                      Text(
                        '${_points(part.points)}${part.limit > 0 ? " / ${part.limit}" : ""}',
                        style: theme.textTheme.labelLarge,
                      ),
                    ],
                  ),
                  if (part.limit > 0) ...[
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: (part.points / part.limit).clamp(0, 1),
                      color: _palette[i % _palette.length],
                      backgroundColor: colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(5),
                      minHeight: 5,
                    ),
                  ],
                ],
              ),
            ),
          if (rating.potential > 0)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                '${tr(context, "Можно получить за посещения", "Attendance points still available")}  +${_points(rating.potential)}',
                style: theme.textTheme.bodySmall,
              ),
            ),
        ],
      ],
    );
  }
}

class _ScoreBar extends CustomPainter {
  const _ScoreBar(this.rating, this.colors);
  final Rating rating;
  final ColorScheme colors;
  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / rating.maximum;
    final bounds = Offset.zero & size;
    final paint = Paint();
    final track = RRect.fromRectAndRadius(bounds, const Radius.circular(7));
    canvas.save();
    canvas.clipRRect(track);
    canvas.drawColor(colors.surfaceContainerHighest, BlendMode.srcOver);
    var x = 0.0;
    final earned = (unit * rating.score).clamp(0.0, size.width);
    void section(double width, Color color) {
      final end = (x + width).clamp(x, earned);
      if (end <= x) return;
      final rect = Rect.fromLTRB(x, 0, end, size.height);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(4)),
        paint..color = color,
      );
      if (x > 0) {
        canvas.drawLine(
          Offset(x, 0),
          Offset(x, size.height),
          paint
            ..color = colors.surface
            ..strokeWidth = 1.5,
        );
      }
      x = end;
    }

    for (final (i, p) in rating.parts.indexed) {
      if (p.points > 0) section(unit * p.points, _palette[i % _palette.length]);
    }
    section(earned - x, colors.primary);
    if (rating.potential > 0) {
      canvas.save();
      canvas.clipRect(
        Rect.fromLTWH(earned, 0, unit * rating.potential, size.height),
      );
      for (double at = earned; at < size.width + size.height; at += 5) {
        canvas.drawLine(
          Offset(at, 0),
          Offset(at - size.height, size.height),
          paint
            ..color = colors.primary
            ..strokeWidth = 2,
        );
      }
      canvas.restore();
    }
    for (final b in rating.borders) {
      final at = unit * b.minimum;
      if (at > 0 && at < size.width) {
        canvas.drawLine(
          Offset(at, 0),
          Offset(at, size.height),
          paint
            ..color = colors.onSurface.withValues(alpha: .65)
            ..strokeWidth = 1,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ScoreBar old) =>
      old.rating != rating || old.colors != colors;
}
