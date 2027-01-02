import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers.dart';

import 'routes.dart';
import 'shrink_to_fit.dart';
import 'widgets.dart';

/// The pause menu: Resume, Restart, Settings, Quit to Home.
/// The caller (the Game screen) sets the paused flag before and after.
Future<void> showPauseOverlay(BuildContext context, WidgetRef ref) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => Dialog(
      backgroundColor: const Color(0xFF6E371B),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: SizedBox(
          width: 460,
          // Too tall for a small screen or large text? Shrink instead of
          // overflowing (NFR-09).
          child: ShrinkToFit(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Paused',
                    style: Theme.of(dialogContext).textTheme.headlineMedium),
                const SizedBox(height: 16),

                // Resume and Restart
                Row(
                  children: [
                    Expanded(
                      child: GButton(
                        'Resume',
                        primary: true,
                        onPressed: () {
                          Navigator.of(dialogContext).pop();
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GButton(
                        'Restart',
                        onPressed: () {
                          // Same settings, a new game.
                          ref
                              .read(gameControllerProvider.notifier)
                              .restartGame();
                          Navigator.of(dialogContext).pop();
                        },
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // Settings and Quit
                Row(
                  children: [
                    Expanded(
                      child: GButton(
                        'Settings',
                        // The menu stays open underneath, so Back returns to it.
                        onPressed: () => Navigator.of(dialogContext)
                            .pushNamed(Routes.settings),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GButton(
                        'Quit to Home',
                        onPressed: () async {
                          final controller =
                              ref.read(gameControllerProvider.notifier);
                          final leave =
                              await showLeaveGameDialog(dialogContext);
                          if (leave != true) return;
                          if (!dialogContext.mounted || !context.mounted)
                            return;
                          Navigator.of(dialogContext).pop(); // close the menu
                          controller.leaveGame();
                          Navigator.of(context).pushNamedAndRemoveUntil(
                            Routes.home,
                            (route) => false,
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Asks before leaving a game. Returns true when the player chooses Leave.
/// The game is saved after every move, so leaving does not lose it.
Future<bool?> showLeaveGameDialog(BuildContext context) {
  return showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: const Color(0xFF6E371B),
      title: const Text('Leave this game?'),
      content: const Text(
        'Your progress is saved. You can continue from the home screen.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Keep playing'),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Leave'),
        ),
      ],
    ),
  );
}
