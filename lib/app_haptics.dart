import 'dart:async';

import 'package:flutter/services.dart';

abstract final class AppHaptics {
  static bool soundsEnabled = true;

  static void selection() => _send(HapticFeedback.selectionClick());
  static void navigation() => _send(HapticFeedback.lightImpact());

  static void action({required bool primary}) {
    _send(
      primary ? HapticFeedback.mediumImpact() : HapticFeedback.selectionClick(),
    );
    if (primary && soundsEnabled) {
      _send(SystemSound.play(SystemSoundType.click));
    }
  }

  static void _send(Future<void> feedback) {
    unawaited(feedback.catchError((Object _) {}));
  }
}
