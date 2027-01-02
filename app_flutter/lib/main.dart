import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'services/sound_service.dart';
import 'state/providers.dart';
import 'ui/screens/error_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  installErrorHandlers();
  // The app is landscape only (decision S-05). Not awaited: nothing may delay
  // the first frame.
  unawaited(SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]));
  final sound = GameSoundService();
  runApp(
    ProviderScope(
      overrides: [soundServiceProvider.overrideWithValue(sound)],
      child: const GebetaApp(),
    ),
  );
  // Sounds are loaded only once the first frame is on screen.
  unawaited(WidgetsBinding.instance.waitUntilFirstFrameRasterized
      .then((_) => sound.init()));
}
