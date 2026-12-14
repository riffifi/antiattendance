import 'package:antiattendance/frontend/typography.dart';
import 'package:material_ui/material_ui.dart';

import '../campus_design.dart';
import '../l10n.dart';
import 'flclashx/chip.dart';
import 'flclashx/frosted_surface.dart';
import 'flclashx/shape.dart';

/// Describes the pass being presented; never owns or starts the NFC service.
class PassStatusPanel extends StatelessWidget {
  const PassStatusPanel({
    super.key,
    required this.running,
    required this.single,
    required this.hasPasses,
    required this.accountLabel,
    required this.selectedCount,
    required this.responded,
    required this.remainingSeconds,
    required this.presented,
    required this.total,
    this.activeDetail,
    this.idleTitle,
  });
  final bool running, single, hasPasses, responded;
  final String? accountLabel;
  final String? activeDetail;
  final String? idleTitle;
  final int selectedCount, remainingSeconds, presented, total;
  @override
  Widget build(BuildContext context) {
    final t = context.appearance;
    final title = running
        ? single
              ? tr(context, 'Пропуск активен', 'Pass is active')
              : tr(context, 'Очередь работает', 'Queue is running')
        : hasPasses
        ? idleTitle ?? tr(context, 'Готовы к проходу', 'Ready for the gate')
        : tr(context, 'Подключите первый пропуск', 'Enroll your first pass');
    final detail = running
        ? single
              ? activeDetail ??
                    tr(
                      context,
                      'Один пропуск активен до остановки или истечения токена.',
                      'This pass stays active until stopped or its token expires.',
                    )
              : responded
              ? trf(
                  context,
                  'Следующий через {seconds} с',
                  'Next pass in {seconds}s',
                  {'seconds': remainingSeconds},
                )
              : tr(
                  context,
                  'Приложите телефон к турникету',
                  'Hold your phone against the gate',
                )
        : !hasPasses
        ? tr(
            context,
            'Подключите пропуска выбранных аккаунтов.',
            'Enroll passes for your selected accounts.',
          )
        : single
        ? tr(
            context,
            'Выберите один пропуск ниже и активируйте его.',
            'Choose one pass below and activate it.',
          )
        : tr(
            context,
            'Выберите людей ниже и запустите очередь.',
            'Choose people below, then start the queue.',
          );
    return Semantics(
      liveRegion: running,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: FrostedSurface(
          radius: AppRadius.xl,
          color: running
              ? Theme.of(context).colorScheme.secondaryContainer
              : t.surface,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CommonChip(label: title),
                if (hasPasses || running) ...[
                  const SizedBox(height: 12),
                  CampusValueTransition(
                    running
                        ? accountLabel ?? '—'
                        : single
                        ? accountLabel ??
                              tr(context, 'Выберите пропуск', 'Choose a pass')
                        : selectedCount == 1
                        ? tr(context, 'Выбран 1 пропуск', '1 pass selected')
                        : trf(
                            context,
                            'Выбрано пропусков: {count}',
                            '{count} passes selected',
                            {'count': selectedCount},
                          ),
                    role: AaType.heading,
                  ),
                ],
                const SizedBox(height: 12),
                AaText(detail, role: AaType.caption, color: t.secondary),
                if (running && !single) ...[
                  const SizedBox(height: 16),
                  CampusProgress.linear(
                    value: total == 0 ? 0 : (presented / total).clamp(0, 1),
                  ),
                  const SizedBox(height: 8),
                  AaText(
                    trf(
                      context,
                      'Предъявлено: {count} из {total}',
                      'Presented: {count} of {total}',
                      {'count': presented, 'total': total},
                    ),
                    role: AaType.caption,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
