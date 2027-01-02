// NFR-09: every screen at four screen sizes and three text scales must lay out
// without a "RenderFlex overflowed" error. Also checked with a notch.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gebeta/app.dart' show gebetaTheme;
import 'package:gebeta/state/fakes.dart';
import 'package:gebeta/state/game_ui_state.dart';
import 'package:gebeta/state/providers.dart';
import 'package:gebeta/ui/screens/game_screen.dart';
import 'package:gebeta/ui/screens/home_screen.dart';
import 'package:gebeta/ui/screens/how_to_play_screen.dart';
import 'package:gebeta/ui/screens/opponent_select_screen.dart';
import 'package:gebeta/ui/screens/result_screen.dart';
import 'package:gebeta/ui/screens/routes.dart';
import 'package:gebeta/ui/screens/settings_screen.dart';
import 'package:gebeta/ui/screens/splash_screen.dart';

import 'screens_test.dart' show SpyController, playing, won;

const _sizes = <String, Size>{
  '640x360': Size(640, 360),
  '844x390': Size(844, 390),
  '1024x480': Size(1024, 480),
  'tablet 1280x800': Size(1280, 800),
};
const _scales = <double>[1.0, 1.3, 2.0];

class _Case {
  const _Case(this.name, this.screen, {this.state, this.openPause = false});

  final String name;
  final Widget screen;
  final GameUiState? state;
  final bool openPause;
}

final _cases = <_Case>[
  const _Case('Splash', SplashScreen()),
  const _Case('Home', HomeScreen()),
  const _Case('Opponent select', OpponentSelectScreen()),
  _Case('Game', const GameScreen(), state: playing()),
  _Case('Game with pause menu', const GameScreen(),
      state: playing(), openPause: true),
  _Case('Result', const ResultScreen(), state: won()),
  const _Case('How to play', HowToPlayScreen()),
  const _Case('Settings', SettingsScreen()),
];

Future<void> _show(
  WidgetTester tester,
  _Case c,
  Size size,
  double scale, {
  bool notch = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  if (notch) {
    const padding = FakeViewPadding(left: 48, right: 48, bottom: 24);
    tester.view.padding = padding;
    tester.view.viewPadding = padding;
  }
  addTearDown(tester.view.reset);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

  Widget stub(String name) => Scaffold(body: Text(name));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        gameControllerProvider.overrideWith(
            () => SpyController(c.state ?? GameUiState.initial())),
        statsStoreProvider.overrideWithValue(FakeStatsStore()),
        savedGameStoreProvider.overrideWithValue(FakeSavedGameStore()),
        settingsStoreProvider.overrideWithValue(FakeSettingsStore()),
      ],
      child: MaterialApp(
        theme: gebetaTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        routes: {
          Routes.home: (_) => stub('HOME'),
          Routes.opponent: (_) => stub('OPPONENT'),
          Routes.game: (_) => stub('GAME'),
          Routes.howToPlay: (_) => stub('HOW TO PLAY'),
          Routes.settings: (_) => stub('SETTINGS'),
        },
        home: c.screen,
      ),
    ),
  );
  // Only the splash screen waits for a timer before it opens the next screen.
  if (c.name == 'Splash') {
    await tester.pump(const Duration(milliseconds: 1700));
  }
 
   if (c.name.startsWith('Game')) {
    // The Game screen may keep animating, so pumpAndSettle would never finish
    // (same approach as game_screen_test.dart).
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  } else {
    await tester.pumpAndSettle();
  }
  if (c.openPause) {
    await tester.tap(find.byTooltip('Pause'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

}

void main() {
  for (final c in _cases) {
    for (final size in _sizes.entries) {
      for (final scale in _scales) {
        testWidgets('${c.name} at ${size.key}, text x$scale', (tester) async {
          await _show(tester, c, size.value, scale);
        });
      }
    }
    testWidgets('${c.name} at 640x360 with a notch, text x1.3', (tester) async {
      await _show(tester, c, const Size(640, 360), 1.3, notch: true);
    });
  }
}
