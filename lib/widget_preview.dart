import 'frontend/campus_glyphs.dart';

import 'package:antiattendance/frontend/typography.dart';
import 'package:material_ui/material_ui.dart';

import 'frontend/dashboard_card.dart';
import 'frontend/flclashx/icons/app_glyphs.dart';
import 'frontend/flclashx/icons/glyph_icon.dart';
import 'frontend/flclashx/shape.dart';
import 'frontend/material_controls.dart';
import 'campus_design.dart';
import 'expressive.dart';
import 'l10n.dart';

Future<bool?> showWidgetPreview(BuildContext context, {required bool nfc}) =>
    showExpressiveSheet<bool>(
      context: context,
      compact: true,
      builder: (context) {
        var compact = false;
        return StatefulBuilder(
          builder: (context, setState) => Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AaText(
                  tr(context, 'Предпросмотр виджета', 'Widget preview'),
                  role: AaType.heading,
                ),
                const SizedBox(height: 16),
                AaSegments<bool>(
                  options: const [false, true],
                  value: compact,
                  labelFor: (small) => small
                      ? tr(context, 'Компактный · 1×1', 'Compact · 1×1')
                      : tr(context, 'С подписью · 2×1', 'Labeled · 2×1'),
                  onChanged: (small) => setState(() => compact = small),
                ),
                const SizedBox(height: 16),
                DashboardCard(
                  radius: AppRadius.xl,
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: WidgetPreview(nfc: nfc, compact: compact),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: CampusButton.filled(
                    onPressed: () => Navigator.pop(context, compact),
                    child: Text(tr(context, 'Добавить виджет', 'Add widget')),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

class WidgetPreview extends StatelessWidget {
  const WidgetPreview({super.key, required this.nfc, required this.compact});
  final bool nfc;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final foreground = dark ? const Color(0xffe6f4f3) : const Color(0xff163433);
    final background = dark ? const Color(0xff163433) : const Color(0xffddf4f1);
    return Container(
      width: compact ? 56 : 144,
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.all(8),
      decoration: ShapeDecoration(color: background, shape: AppShape.xl),
      child: Row(
        mainAxisAlignment: compact
            ? MainAxisAlignment.center
            : MainAxisAlignment.start,
        spacing: 8,
        children: [
          GlyphIcon(
            nfc ? nfcGlyph : AppGlyphs.qrCode,
            size: 28,
            color: foreground,
          ),
          if (!compact)
            Expanded(
              child: Text(
                nfc
                    ? tr(context, 'Пропуска', 'Passes')
                    : tr(context, 'Отметить всех', 'Mark all'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: foreground,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
