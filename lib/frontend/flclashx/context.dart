import 'package:material_ui/material_ui.dart';

extension DockContext on BuildContext {
  ColorScheme get colorScheme => Theme.of(this).colorScheme;

  Duration motionDuration(Duration duration) =>
      MediaQuery.disableAnimationsOf(this) ? Duration.zero : duration;
}
