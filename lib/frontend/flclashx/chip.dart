import 'package:antiattendance/frontend/flclashx/color.dart';
import 'package:antiattendance/frontend/flclashx/context.dart';
import 'package:antiattendance/frontend/flclashx/cursor.dart';

import 'icons/app_glyphs.dart';
import 'icons/glyph_icon.dart';

import 'package:antiattendance/frontend/flclashx/shape.dart';
import 'package:antiattendance/frontend/flclashx/surface.dart';
import 'package:antiattendance/frontend/flclashx/typography.dart';
import 'package:material_ui/material_ui.dart';

class CommonChip extends StatelessWidget {
  final String label;
  final VoidCallback? onDeleted;

  const CommonChip({super.key, required this.label, this.onDeleted});

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final foregroundColor = colorScheme.onSurfaceVariant;
    final content = Padding(
      padding: EdgeInsets.only(
        left: 8,
        right: onDeleted != null ? 6 : 8,
        top: 3,
        bottom: 3,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.caption1
                  .of(context, emphasized: true)
                  .copyWith(color: foregroundColor),
            ),
          ),
          if (onDeleted != null)
            InkWell(
              mouseCursor: clickableCursor,
              onTap: onDeleted,
              customBorder: AppShape.circle,
              focusColor: colorScheme.primary.opacity30,
              child: GlyphIcon(
                AppGlyphs.close,
                size: 14,
                color: foregroundColor,
              ),
            ),
        ],
      ),
    );
    return Material(
      color: context.raisedSurfaceLevel.colorOf(colorScheme),
      shape: AppShape.sm,
      clipBehavior: Clip.antiAlias,
      child: content,
    );
  }
}
