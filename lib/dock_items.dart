import 'frontend/campus_glyphs.dart';

import 'package:material_ui/material_ui.dart';

import 'frontend/flclashx/icons/app_glyphs.dart';
import 'frontend/flclashx/icons/glyph.dart';
import 'l10n.dart';

const defaultDock = [0, 1, 2, 3];
List<String> dockLabels(BuildContext context) => [
  tr(context, 'Посещаемость', 'Attendance'),
  tr(context, 'Расписание', 'Schedule'),
  tr(context, 'Пропуска', 'Passes'),
  tr(context, 'Сервисы', 'Services'),
  tr(context, 'Оценки', 'Grades'),
  tr(context, 'Оборудование', 'Equipment'),
  tr(context, 'Сегодня', 'Today'),
  tr(context, 'Сравнение', 'Compare'),
  tr(context, 'Карты', 'Maps'),
  tr(context, 'Профиль', 'Profile'),
  tr(context, 'Пульс', 'Inbox'),
  tr(context, 'Заявления', 'Applications'),
  tr(context, 'Журнал', 'Journal'),
  tr(context, 'Иностранный язык', 'Foreign language'),
  tr(context, 'Изменения расписания', 'Schedule changes'),
  tr(context, 'Курсы', 'Courses'),
  tr(context, 'Справочник студента', 'Student handbook'),
  tr(context, 'Задания СДО', 'Coursework'),
];
const dockIcons = [
  AppGlyphs.checkCircle,
  Glyph([
    GlyphBox(3.5, 5, 20.5, 21, 3),
    GlyphPolyline([
      GlyphVertex(3.5, 10),
      GlyphVertex(20.5, 10),
    ], role: GlyphRole.detail),
    GlyphPolyline([GlyphVertex(8, 3), GlyphVertex(8, 7)], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(16, 3),
      GlyphVertex(16, 7),
    ], role: GlyphRole.line),
    GlyphCircle(8.5, 15, 1, role: GlyphRole.detail, solid: true),
    GlyphCircle(12, 15, 1, role: GlyphRole.detail, solid: true),
    GlyphCircle(15.5, 15, 1, role: GlyphRole.detail, solid: true),
  ]),
  Glyph([
    GlyphBox(3, 5, 21, 19, 3),
    GlyphCircle(8.5, 10, 1.6, role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(6, 15),
      GlyphVertex(11, 15),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(14, 10),
      GlyphVertex(18, 10),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(14, 14),
      GlyphVertex(18, 14),
    ], role: GlyphRole.detail),
  ]),
  AppGlyphs.appsList,
  AppGlyphs.logs,
  AppGlyphs.devices,
  AppGlyphs.dashboard,
  AppGlyphs.split,
  AppGlyphs.pin,
  AppGlyphs.account,
  inboxGlyph,
  AppGlyphs.compose,
  journalGlyph,
  AppGlyphs.language,
  AppGlyphs.sync,
  AppGlyphs.resources,
  AppGlyphs.profiles,
  AppGlyphs.listAdd,
];
