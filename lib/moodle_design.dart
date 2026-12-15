part of 'moodle_report.dart';

const _hues = [181.0, 257.0, 27.0, 330.0, 211.0, 154.0];
Color _ink(BuildContext context, int index) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return HSLColor.fromAHSL(
    1,
    _hues[index % _hues.length],
    .73,
    dark ? .73 : .34,
  ).toColor();
}

class _Symbol extends StatelessWidget {
  const _Symbol(this.icon, this.color, {this.size = 40});
  final IconData icon;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: color.withValues(alpha: .13),
      borderRadius: BorderRadius.circular(size * .34),
    ),
    child: Icon(icon, color: color, size: size * .55),
  );
}

class _CourseArt extends CustomPainter {
  const _CourseArt(this.ink, this.variant);
  final Color ink;
  final int variant;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = ink.withValues(alpha: .26);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(size.width * .72, size.height * .38);
    canvas.rotate(-.53 + variant % 3 * .45);
    for (int j = 0; j < 12; j++) {
      final r = 17.0 + j * 4;
      canvas.rotate(.068);
      if (variant % 2 == 0) {
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset.zero,
            width: r * 2.7,
            height: r * 1.52,
          ),
          pen,
        );
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: r * 2.25,
              height: r * 1.85,
            ),
            Radius.circular(r * .34),
          ),
          pen,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CourseArt old) =>
      ink != old.ink || variant != old.variant;
}

class _CourseTile extends StatelessWidget {
  const _CourseTile(
    this.course,
    this.index,
    this.checked,
    this.percent,
    this.onGrade,
  );
  final bool checked;
  final double? percent;
  final ValueChanged<double?> onGrade;
  final MoodleTotal course;
  final int index;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = _ink(context, index);
    final report = course.report;
    final content = report == null ? null : courseContentUri(report);
    void open(Uri uri) => Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => _ReadReport(uri, course.title, onGrade: onGrade),
      ),
    );
    Widget action(IconData icon, String name, Uri target) => CampusButton.text(
      onPressed: () => open(target),
      child: Wrap(
        spacing: 7,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.center,
        children: [Icon(icon, size: 19), Text(name)],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: DashboardCard(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    color.withValues(alpha: .05),
                    color.withValues(alpha: .15),
                  ],
                ),
              ),
              child: Stack(
                children: [
                  Positioned(
                    right: 0,
                    top: 0,
                    bottom: 0,
                    width: 115,
                    child: CustomPaint(painter: _CourseArt(color, index)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(17, 17, 17, 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                course.title,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  height: 1.24,
                                ),
                              ),
                              if (course.rank.isNotEmpty && course.rank != '-')
                                Padding(
                                  padding: const EdgeInsets.only(top: 9),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.leaderboard_rounded,
                                        color: color,
                                        size: 16,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          '${tr(context, "Место", "Rank")} · ${course.rank}',
                                          style: theme.textTheme.labelMedium,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (!{'', '-', '—', '–'}.contains(course.grade)) ...[
                          const SizedBox(width: 14),
                          Container(
                            constraints: const BoxConstraints(
                              maxWidth: 98,
                              minWidth: 56,
                              minHeight: 52,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surface,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Center(
                              widthFactor: 1,
                              child: Text(
                                course.grade.isEmpty ? '—' : course.grade,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  color: color,
                                  fontWeight: FontWeight.w800,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (checked) MoodleControlBar(percent: percent, color: color),
            if (report != null && content != null)
              LayoutBuilder(
                builder: (context, box) {
                  final small =
                      box.maxWidth < 300 ||
                      MediaQuery.textScalerOf(context).scale(14) > 18;
                  final actions = [
                    action(
                      Icons.menu_book_rounded,
                      tr(context, 'Материалы', 'Materials'),
                      content,
                    ),
                    action(
                      Icons.bar_chart_rounded,
                      tr(context, 'Оценки', 'Grades'),
                      report,
                    ),
                  ];
                  return small
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: actions,
                        )
                      : Row(
                          children: [
                            Expanded(child: actions.first),
                            Container(
                              width: 1,
                              height: 19,
                              color: theme.dividerColor,
                            ),
                            Expanded(child: actions.last),
                          ],
                        );
                },
              ),
          ],
        ),
      ),
    );
  }
}

double? markFraction(MoodleMark m) {
  double? number(String s) => double.tryParse(s.trim().replaceAll(',', '.'));
  for (final text in [m.percentage, m.grade]) {
    if (text.trim().endsWith('%')) {
      final n = number(text.trim().replaceFirst('%', ''));
      if (n != null && n.isFinite && n >= 0 && n <= 100) return n / 100;
    }
  }
  final range = m.range.split(RegExp('[–—-]'));
  final n = number(m.grade);
  if (range.length != 2 || n == null || !n.isFinite) return null;
  final min = number(range.first), max = number(range.last);
  if (min == null ||
      max == null ||
      !min.isFinite ||
      !max.isFinite ||
      max <= min ||
      n < min ||
      n > max) {
    return null;
  }
  return (n - min) / (max - min);
}

class _GradeSummary extends StatelessWidget {
  const _GradeSummary(this.title, this.percent, this.marks);
  final String title;
  final double? percent;
  final List<MoodleMark> marks;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), color = theme.colorScheme;
    final count = marks
        .where((m) => !['', '-', '—', '–'].contains(m.grade.trim()))
        .length;
    final n = percent;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 16),
          DashboardCard(
            padding: const EdgeInsets.all(18),
            child: LayoutBuilder(
              builder: (context, box) {
                final ring = SizedBox.square(
                  dimension: 102,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: CircularProgressIndicator(
                          value: n == null
                              ? count / (marks.isEmpty ? 1 : marks.length)
                              : n / 100,
                          strokeWidth: 9,
                          strokeCap: StrokeCap.round,
                          backgroundColor: color.primary.withValues(alpha: .13),
                          color: color.primary,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(10),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            n == null
                                ? '$count / ${marks.length}'
                                : '${n.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}%',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
                final caption = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      n == null
                          ? tr(context, 'Оценено', 'Graded')
                          : tr(
                              context,
                              'Процент выполнения ТК',
                              'Current assessment completion',
                            ),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (n != null) ...[
                      const SizedBox(height: 9),
                      CommonChip(
                        label:
                            '${tr(context, "Оценено", "Graded")} · $count / ${marks.length}',
                      ),
                    ],
                  ],
                );
                return box.maxWidth < 243 ||
                        MediaQuery.textScalerOf(context).scale(14) > 20
                    ? Column(
                        children: [ring, const SizedBox(height: 16), caption],
                      )
                    : Row(
                        children: [
                          ring,
                          const SizedBox(width: 22),
                          Expanded(child: caption),
                        ],
                      );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _MarkTile extends StatelessWidget {
  const _MarkTile(this.mark);
  final MoodleMark mark;
  @override
  Widget build(BuildContext context) {
    final m = mark;
    final theme = Theme.of(context);
    final fraction = markFraction(m);
    final details = [
      if (m.range.isNotEmpty) m.range,
      if (m.percentage.isNotEmpty && m.percentage != m.grade) m.percentage,
    ];
    final ink = theme.colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DashboardCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Text(m.name, style: theme.textTheme.titleMedium),
                ),
                const SizedBox(width: 10),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * .29,
                  ),
                  child: Text(
                    m.grade.isEmpty ? '—' : m.grade,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: ink,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
            if (fraction != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: LinearProgressIndicator(
                  value: fraction,
                  borderRadius: BorderRadius.circular(12),
                  minHeight: 7,
                  color: ink,
                  backgroundColor: ink.withValues(alpha: .13),
                ),
              ),
            if (details.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  details.join(' · '),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            if (!['', '-', '—'].contains(m.feedback)) ...[
              const Divider(height: 24),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.chat_bubble_outline_rounded, color: ink, size: 18),
                  const SizedBox(width: 10),
                  Expanded(child: SelectableText(m.feedback)),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class MoodleWelcome extends StatelessWidget {
  const MoodleWelcome({super.key, required this.signIn, this.catalog});
  final VoidCallback signIn;
  final VoidCallback? catalog;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: SizedBox.square(
                    dimension: 166,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned.fill(
                          child: Transform.translate(
                            offset: const Offset(-34, 18),
                            child: CustomPaint(
                              painter: _CourseArt(theme.colorScheme.primary, 0),
                            ),
                          ),
                        ),
                        Container(
                          width: 84,
                          height: 84,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(28),
                          ),
                          child: Icon(
                            Icons.school_rounded,
                            color: theme.colorScheme.onPrimaryContainer,
                            size: 44,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  tr(context, 'Мои курсы', 'My courses'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  tr(
                    context,
                    'Войдите в СДО, чтобы открыть материалы, задания и оценки.',
                    'Sign in to Moodle to see your materials, assignments and grades.',
                  ),
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 28),
                CampusButton.filled(
                  onPressed: signIn,
                  child: Text(
                    tr(context, 'Войти через МИРЭА', 'Sign in with MIREA'),
                  ),
                ),
                if (catalog != null)
                  CampusButton.text(
                    onPressed: catalog,
                    child: Text(tr(context, 'Каталог', 'Catalog')),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
