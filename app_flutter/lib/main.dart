import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'services/sound_service.dart';
import 'state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The app is landscape only (decision S-05).
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  // TODO(U2): load SettingsStore and call AiService.init() behind the splash screen.
  final sound = GameSoundService();
  unawaited(sound.init()); // the app does not wait for the sounds
  runApp(
    ProviderScope(
      overrides: [soundServiceProvider.overrideWithValue(sound)],
      child: const GebetaApp(),
    ),
  );
}
