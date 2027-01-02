import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers.dart';
import 'palette.dart';
import 'routes.dart';

/// Lets the error screen navigate even when the failing widget cannot.
final navigatorKey = GlobalKey<NavigatorState>();

void _log(Object error, StackTrace? stack) {
  debugPrint('Gebeta error: $error\n$stack');
}

/// Logs uncaught errors locally. In release builds a broken widget is replaced
/// by [friendlyErrorWidget]; debug builds keep the red error widget.
void installErrorHandlers({bool release = kReleaseMode}) {
  FlutterError.onError = (details) => _log(details.exception, details.stack);
  PlatformDispatcher.instance.onError = (error, stack) {
    _log(error, stack);
    return true; // handled: the app keeps running
  };
  if (release) ErrorWidget.builder = friendlyErrorWidget;
}

Widget friendlyErrorWidget(FlutterErrorDetails details) => const ErrorScreen();

void _goHome() {
  final navigator = navigatorKey.currentState;
  if (navigator == null) return;
  // Stop the current game but keep the saved one.
  ProviderScope.containerOf(navigator.context, listen: false)
      .read(gameControllerProvider.notifier)
      .leaveGame();
  navigator.pushNamedAndRemoveUntil(Routes.home, (route) => false);
}

class ErrorScreen extends StatelessWidget {
  const ErrorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // No theme or Directionality is assumed: this can replace any widget.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: LimitedBox(
        maxWidth: 400,
        maxHeight: 300,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _goHome,
          child: const ColoredBox(
            color: GebetaColors.woodDark,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Something went wrong, tap to go home',
                  style: TextStyle(color: GebetaColors.gold, fontSize: 20),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
