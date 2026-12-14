import 'dart:math' as math;

import 'flclashx/icons/glyph.dart';

const nfcGlyph = Glyph([
  GlyphCircle(5, 12, 1.4, role: GlyphRole.line, solid: true),
  GlyphArc(5, 12, 5, -math.pi / 4, math.pi / 2, role: GlyphRole.line),
  GlyphArc(5, 12, 9.5, -math.pi / 4, math.pi / 2, role: GlyphRole.line),
  GlyphArc(5, 12, 14, -math.pi / 4, math.pi / 2, role: GlyphRole.line),
]);

const inboxGlyph = Glyph([
  GlyphBox(2.5, 4.5, 21.5, 19.5, 3),
  GlyphPolyline([
    GlyphVertex(3.5, 6.5),
    GlyphVertex(12, 13, 1.3),
    GlyphVertex(20.5, 6.5),
  ], role: GlyphRole.detail),
]);

const journalGlyph = Glyph([
  GlyphBox(4.5, 3, 20, 21, 2.5),
  GlyphPolyline([
    GlyphVertex(2.5, 8),
    GlyphVertex(6.5, 8),
  ], role: GlyphRole.detail),
  GlyphPolyline([
    GlyphVertex(2.5, 16),
    GlyphVertex(6.5, 16),
  ], role: GlyphRole.detail),
  GlyphPolyline([
    GlyphVertex(9, 12),
    GlyphVertex(11.5, 14.5),
    GlyphVertex(16.5, 9.5),
  ], role: GlyphRole.line),
]);
