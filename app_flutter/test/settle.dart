import 'package:flutter_test/flutter_test.dart';

/// Use instead of pumpAndSettle on screens with the Flame board: its game loop
/// asks for frames forever, so pumpAndSettle always times out there.
extension Settle on WidgetTester {
  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await pump(const Duration(milliseconds: 100));
    }
  }
}
