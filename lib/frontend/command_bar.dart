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

/// Inline actions that belong to a page section.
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
      color: Colors.transparent,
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
                child: FilledButton.tonalIcon(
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

/// Extra actions live in the header without obscuring page content.
class CampusCommandMenu extends StatelessWidget {
  const CampusCommandMenu({super.key, required this.commands});

  final List<CampusCommand> commands;

  @override
  Widget build(BuildContext context) {
    if (commands.length == 1) {
      final command = commands.single;
      return IconButton.filledTonal(
        tooltip: command.tooltip ?? command.label,
        icon: CampusIcon(command.icon, size: 20),
        onPressed: command.onPressed,
      );
    }
    return PopupMenuButton<CampusCommand>(
      icon: const Icon(Icons.more_horiz_rounded),
      onSelected: (command) => command.onPressed?.call(),
      itemBuilder: (context) => [
        for (final command in commands)
          PopupMenuItem(
            value: command,
            enabled: command.onPressed != null,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CampusIcon(command.icon, size: 20),
              title: Text(command.label),
            ),
          ),
      ],
    );
  }
}
