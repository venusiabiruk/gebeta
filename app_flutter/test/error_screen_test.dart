// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gebeta/ui/screens/error_screen.dart';
import 'package:gebeta/ui/screens/routes.dart';

void main() {
  testWidgets('a thrown error shows the friendly screen, and a tap goes home',
      (tester) async {
    final original = ErrorWidget.builder;
    ErrorWidget.builder = friendlyErrorWidget;
    try {
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          navigatorKey: navigatorKey,
          initialRoute: '/broken',
          onGenerateInitialRoutes: (_) => [
            MaterialPageRoute<void>(
              builder: (_) => Builder(builder: (_) => throw StateError('boom')),
            ),
          ],
          routes: {Routes.home: (_) => const Text('HOME')},
        ),
      ));
      expect(tester.takeException(), isStateError);
      expect(find.text('Something went wrong, tap to go home'), findsOneWidget);

      await tester.tap(find.byType(ErrorScreen));
      await tester.pumpAndSettle();
      expect(find.text('HOME'), findsOneWidget);
    } finally {
      ErrorWidget.builder = original;
    }
  });
}
