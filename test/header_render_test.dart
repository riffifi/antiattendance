import 'dart:ui' as ui;

import 'package:antiattendance/frontend/frosted_header.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('header softens contrast continuously toward toolbar', (
    tester,
  ) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: RepaintBoundary(
            key: key,
            child: const SizedBox(
              width: 160,
              height: 100,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: ColoredBox(color: Colors.black)),
                      Expanded(child: ColoredBox(color: Colors.white)),
                    ],
                  ),
                  FrostedHeader(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      int contrast(int y) =>
          data.getUint8((y * 160 + 81) * 4) - data.getUint8((y * 160 + 78) * 4);
      expect(contrast(50), lessThan(45));
      expect(contrast(99), greaterThan(235));
      for (int y = 52; y < 100; y++) {
        expect((contrast(y) - contrast(y - 1)).abs(), lessThan(20));
      }
      image.dispose();
    });
  });
}
