import 'package:flutter/material.dart';

import '../app_haptics.dart';
import '../icons/campus_icon.dart';

@immutable
class CampusCommand {
  const CampusCommand({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.tooltip,
  });
  final IconData icon;
  final String label;
  final String? tooltip;
  final VoidCallback? onPressed;
}

/// Contextual actions in a tonal surface above the app dock.
class CampusCommandBar extends StatelessWidget {
  const CampusCommandBar({
    super.key,
    required this.commands,
    this.active = true,
  });
  final List<CampusCommand> commands;
  final bool active;

  @override
  Widget build(BuildContext context) {
    if (!active || commands.isEmpty) return const SizedBox.shrink();
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final command in commands)
              Tooltip(
                message: command.tooltip ?? command.label,
                child: TextButton.icon(
                  icon: CampusIcon(command.icon, size: 20),
                  label: Text(command.label),
                  onPressed: command.onPressed == null
                      ? null
                      : () {
                          AppHaptics.action(primary: false);
                          command.onPressed!();
                        },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
