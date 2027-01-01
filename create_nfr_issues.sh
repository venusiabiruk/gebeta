#!/usr/bin/env bash
# Creates the non-functional requirement issues for Gebeta on GitHub.
# Run from anywhere inside your gebeta folder, after `gh auth login`.
# Safe to run twice: an issue whose title already exists is skipped.
set -u
REPO="venusiabiruk/gebeta"
gh auth status >/dev/null 2>&1 || { echo "Run 'gh auth login' first."; exit 1; }
gh label create "non-functional" --repo "$REPO" --color 5319E7 \
  --description "Quality requirement (speed, reliability, accessibility...)" 2>/dev/null || true
EXISTING="$(gh issue list --repo "$REPO" --state all --limit 500 --json title --jq '.[].title')"

mk() { # mk "title" <<'EOF' ... EOF   (body on stdin)
  local title="$1" body; body="$(cat)"
  if printf '%s\n' "$EXISTING" | grep -qxF "$title"; then echo "skip   $title"; return; fi
  if gh issue create --repo "$REPO" --title "$title" --label "non-functional" --body "$body" >/dev/null
  then echo "created $title"; else echo "FAILED  $title"; fi
}

mk "NFR-01: Cold start to the home screen in under 2 seconds" <<'EOF'
## Goal
The app is usable quickly after the icon is tapped, even on a mid-range phone.

## Tasks
- Measure cold start (tap on icon -> home screen drawn) in a **release/profile** build, not debug: `flutter run --profile`, then note the time to first frame (`flutter run --profile --trace-startup` writes `build/start_up_info.json`).
- Do slow work (loading `weights.json`, sounds, saved game) **after** the home screen is shown, or behind the splash screen, never before the first frame.
- Record the numbers in `docs/decisions.md` (device, Flutter version, time).

## Done when
- Time to first frame is under 2 s on a mid-range Android phone (name the phone in the issue).
- The numbers are written down and the method can be repeated by anyone.

## Why
A game that starts slowly feels broken; the splash screen must not hide a blocked main thread.
EOF

mk "NFR-02: Board animation holds 60 fps, including a 40-seed hole" <<'EOF'
## Goal
Seed animation and the pulsing/rotating rings stay smooth.

## Tasks
- Open Flutter DevTools > Performance on a real phone, play a long relay turn and a capture, with a hole holding 40 seeds.
- Check frame build and raster times stay under 16 ms (60 Hz) most of the time; note any frame over 32 ms.
- Fix hot spots (for example objects created in `render`/`update`, repeated `Paint` or `Path` allocation in `board_painter.dart`).
- Add the result to `docs/decisions.md`.

## Done when
- No visible stutter during a full turn on a real phone.
- DevTools shows no repeated janky frames during animation (screenshot in the PR).

## Depends on
U1-05 (BoardView plays events with the Flame board)
EOF

mk "NFR-03: The AI never freezes the screen (move time budget per level)" <<'EOF'
## Goal
Thinking time of the computer opponent never blocks drawing or taps.

## Tasks
- Measure the time of one move for every level on a real phone, worst case (opening and mid-game), in a profile build.
- Run the search off the UI thread (a Dart `Isolate`, e.g. `compute`) if any level can take more than about 50 ms.
- Set a maximum: no level may take more than 3 s per move. If a search can exceed that, add an iteration limit or time limit that returns the best move found so far.
- Show a small "thinking" state while waiting.

## Done when
- Table of level vs. slowest measured move time is in `docs/decisions.md`.
- The pause button and the Skip button still react while the computer thinks.
EOF

mk "NFR-04: The app never crashes when the network weights are missing or broken" <<'EOF'
## Goal
A missing, empty, truncated or wrong-version `weights.json` / `manifest.json` never breaks the game.

## Tasks
- Add tests in `app_flutter/test/` for: file missing, empty file, invalid JSON, wrong `format`/`version`, wrong layer shapes, `useNetworkForMaster: true` with no weights file.
- Each case must fall back to the minimax level and log one `AI fallback:` line (the app already logs this).
- Manual check on a phone: delete the weights file from the build, play a full game at every level.

## Done when
- All the cases above are automated tests and pass.
- A full game against every level works with no weights file.

## Depends on
A3-06 (Dart network), M6 fallback behaviour
EOF

mk "NFR-05: A game in progress survives the app being killed" <<'EOF'
## Goal
If Android/iOS closes the app, the player can continue the same game.

## Tasks
- Save the game (position, whose turn, mode, level, flip) after every finished turn, not only on exit.
- On start, load it; if the file is missing or damaged, ignore it and show the home screen (never crash).
- Test: save, kill the app (`adb shell am force-stop <package>`), reopen, check the same position.
- Add storage tests for a corrupted save file.

## Done when
- Killing the app in the middle of a game and reopening it continues from the last finished turn.
- Corrupted save data starts a fresh app without an error screen.
EOF

mk "NFR-06: Engine rules in Python and Dart are compared automatically in CI" <<'EOF'
## Goal
The two engines (`engine_python/gebeta/` and `app_flutter/lib/engine/`) can never silently disagree on a rule.

## Tasks
- Generate a file of positions and moves with the Python engine (state, move, resulting state, events) and commit it as test data.
- The Dart test (`crosscheck_test.dart` or a new one) replays every case and compares state and events exactly.
- Regenerating the file must give identical output (fixed seed).
- Run both in CI on every pull request.

## Done when
- A deliberate rule change in only one engine makes CI fail.
- At least 1000 random positions plus the spec examples are compared.
EOF

mk "NFR-07: Accessibility: contrast, tap size and not relying on colour alone" <<'EOF'
## Goal
The game is readable and playable by people with low vision, colour-blindness or large fingers.

## Tasks
- Text contrast at least 4.5:1, rings/icons at least 3:1, in both dark and light wood themes (`board_palette_test.dart` already tests the rings; extend it to text and pill colours).
- Every button and every hole tap area at least 48x48 dp on the smallest supported phone.
- Legal holes must not be shown by gold colour alone: keep the ring **shape** plus the pulse, and test with a colour-blindness simulator (Android: Developer options > Simulate color space).
- List any failure in the PR and fix it.

## Done when
- Contrast tests pass for both themes.
- Tap areas measured on the smallest target screen.
EOF

mk "NFR-08: Screen reader support (Semantics) for the board and the screens" <<'EOF'
## Goal
TalkBack (Android) and VoiceOver (iOS) can describe the board and let the player move.

## Tasks
- The Flame board is drawn on a canvas, so add a `Semantics` layer in `BoardView`: one node per hole ("Hole 3, 4 seeds, tappable") and per pit ("Your pit, 12 seeds"), plus a live announcement of whose turn it is and of the result of each move.
- All icon-only buttons (back, pause) get a `semanticLabel`/tooltip.
- Widget test with `tester.getSemantics`.

## Done when
- With TalkBack on, a complete game can be played using only swipe and double-tap.
EOF

mk "NFR-09: Layout works on small and large phones, notches and text scaling" <<'EOF'
## Goal
Nothing is cut off or overlapping on the screens people really use.

## Tasks
- Lock to landscape (already the design) and respect safe areas (notch, rounded corners, gesture bar).
- Test the game screen and menus at: 640x360, 844x390 (design size), 1024x480, a tablet, and text scale 1.0 / 1.3 / 2.0 (`MediaQuery` override in widget tests).
- Fix overflows (yellow/black stripes) and clipped text; use `FittedBox`/`Flexible` where needed.

## Done when
- Widget tests render each screen at the sizes above with no `RenderFlex overflowed` errors.
- Checked by eye on at least 2 real phones of different size.
EOF

mk "NFR-10: Pause the game loop when the app is in the background or the board is idle" <<'EOF'
## Goal
No battery or CPU use when the player cannot see the board.

## Tasks
- Listen to `AppLifecycleState`: pause the Flame game (`pauseEngine`), music and any timers when the app goes to the background; resume on return without changing the position.
- When nothing animates (no turn, no glowing hole), do not redraw every frame if it can be avoided.
- Test that a turn in progress finishes correctly after a background/foreground cycle.
- Note: a game that never stops animating makes `pumpAndSettle()` time out in widget tests; give tests a way to freeze the board.

## Done when
- Profile build: CPU close to idle while the app is in the background.
- Widget tests can use `pumpAndSettle()` with the board on screen.
EOF

mk "NFR-11: Sound and music respect the settings, interruptions and the silent mode" <<'EOF'
## Goal
Audio never surprises the player.

## Tasks
- Sound and music switches apply immediately and are remembered.
- Music pauses when the app is backgrounded or a call/other audio interrupts, and resumes afterwards only if it was playing.
- A missing or failing sound file is logged and ignored (never an exception on screen).
- Sound effects stay in sync with events (`onEventStarted`), also when the animation is skipped.

## Done when
- Tests with a fake sound service cover on/off, missing file and skip.
- Manual check with an incoming call on a real phone.
EOF

mk "NFR-12: The app works fully offline and asks for no permissions" <<'EOF'
## Goal
No internet is needed; no permission is requested.

## Tasks
- Check `android/app/src/main/AndroidManifest.xml` (release): there must be no `INTERNET`, location, storage, microphone or camera permission. (The debug/profile manifests add INTERNET for hot reload; that is fine.)
- Check `ios/Runner/Info.plist` for unused usage-description keys.
- Run a full game with airplane mode on.
- List the packages in `pubspec.yaml` that could use the network (analytics, ads, crash reporters); there must be none.

## Done when
- A release build installs with an empty permission list (`aapt dump permissions` or the Play Console report).
EOF

mk "NFR-13: Privacy: nothing leaves the phone" <<'EOF'
## Goal
No personal data is collected, and we can say so honestly.

## Tasks
- Stored data is only settings and the saved game, in the app's private storage.
- No analytics, advertising id, or crash reporting that uploads data (unless a later issue adds it with consent).
- Write a short "Privacy" paragraph for the store listing and the About screen.

## Done when
- The paragraph is in `docs/` and shown in the app, and matches what the code does.
EOF

mk "NFR-14: App size budget" <<'EOF'
## Goal
The download stays small.

## Tasks
- Measure `flutter build apk --release --split-per-abi` and `flutter build appbundle` sizes; record them.
- Set a budget (suggested: under 40 MB per ABI) and list the biggest items (`flutter build apk --analyze-size`): fonts, sounds, images, weights file.
- Compress audio, subset fonts (only the weights actually used), remove unused assets.
- Keep `weights.json` small (it is about 25k numbers per layer; if it ever grows, consider a binary format).

## Done when
- Size table in `docs/decisions.md`, release build within the budget.
EOF

mk "NFR-15: Supported OS versions and device test matrix" <<'EOF'
## Goal
We know exactly which phones the app is promised to work on.

## Tasks
- Set and document the minimum Android API level (`minSdk`) and iOS version.
- Run the release build on at least: one low-end Android phone, one recent Android phone, and an emulator at the minimum version (and an iPhone if one is available).
- Fill a table: device, OS, start OK, a full game OK, sound OK, notes.

## Done when
- Table in `docs/` and every row passes, or has a linked bug.
EOF

mk "NFR-16: Errors never show a red screen; unexpected errors are logged" <<'EOF'
## Goal
An unexpected exception degrades gracefully.

## Tasks
- In `main()` set `FlutterError.onError` and `PlatformDispatcher.instance.onError`, log the error and stack locally, and show a friendly "Something went wrong, tap to go home" screen in release mode instead of the red error widget (`ErrorWidget.builder`).
- If `BoardView` finds a mismatch with `expectedAfter` it already logs and snaps; make sure that log line is easy to find (`BoardView:` prefix).
- Test that a thrown error in a screen shows the friendly screen.

## Done when
- A forced exception in a release build shows the friendly screen and the app keeps running.
EOF

mk "NFR-17: Analyze, format and tests are clean and enforced in CI" <<'EOF'
## Goal
Every pull request is checked automatically.

## Tasks
- GitHub Actions workflow running on every pull request: `dart format --set-exit-if-changed .`, `flutter analyze`, `flutter test` (in `app_flutter/`), and `python run_ai_tests.py` + engine tests (in `engine_python/`).
- Get `flutter analyze` to zero issues (see NFR-18) and make it a required check.
- Protect `main`: pull request + passing checks before merge.

## Done when
- A PR with a failing test or a formatting error cannot be merged.
EOF

mk "NFR-18: Fix the 35 flutter analyze infos (deprecated material import, unused imports, const)" <<'EOF'
## Goal
`flutter analyze` reports **No issues found**.

## Current output (35 infos, no errors or warnings)
- 31x `deprecated_member_use`: `package:flutter/material.dart` is reported as deprecated in favour of `package:material_ui/material_ui.dart` (lib/ and test/).
- 2x `unnecessary_import` of `package:flutter/foundation.dart`: `lib/ui/screens/game_screen.dart:1`, `lib/ui/screens/settings_screen.dart:1`.
- 1x `prefer_const_constructors`: `lib/ui/screens/widgets.dart:136`.

## Tasks
- Run `dart fix --dry-run`, then `dart fix --apply` for the 3 easy ones.
- For the material import: first check the Flutter version (`flutter --version`) and whether `material_ui` is an allowed package in `pubspec.yaml` (the file lists only allowed packages; ask the team before adding one). If it is, migrate all files in one small PR with a search-and-replace; if not, pin the Flutter version the team uses and document why the info is ignored (`analysis_options.yaml`: `deprecated_member_use: ignore` only for that import, not globally).
- Re-run `flutter test` after the change.

## Done when
- `flutter analyze` prints `No issues found!` (or only the documented ignore).
EOF

mk "NFR-19: Reproducible games: a seed and a move log for bug reports" <<'EOF'
## Goal
Any bug seen in a game can be replayed.

## Tasks
- The AI uses a seeded random generator (the Python side already takes a seed); in the app, store the seed with each game.
- Keep the move list of the current game (hole per turn) and add a hidden "Copy game log" in Settings (debug builds is enough) that copies seed, level and moves as text.
- A test that replays a log through the engine and reaches the same final state and events.

## Done when
- Pasting a log into a test reproduces the exact game.
EOF

mk "NFR-20: Weights file integrity: checksum and version check before use" <<'EOF'
## Goal
A damaged or mismatched model file is never used.

## Tasks
- Put a SHA-256 of `weights.json` in `manifest.json` when exporting (`export.py`), with the model name and gate results (it already records the gates).
- The app verifies format, version, layer shapes (already done in `Network.fromJson`) **and** the checksum before enabling the network; otherwise logs `AI fallback:` and uses minimax.
- Test: change one number in the file, expect fallback.

## Done when
- Tampered or truncated weights are rejected by an automatic test.

## Depends on
A3-02 (export), A3-06 (Dart network)
EOF

mk "NFR-21: Texts ready for translation (English now, Amharic possible later)" <<'EOF'
## Goal
Adding a language later does not mean touching every screen.

## Tasks
- Move every user-visible string (menus, "Your turn: tap a glowing hole", result texts, how-to-play) into one place (Flutter `gen-l10n` with an `.arb` file, or a single `strings.dart`).
- Make sure the chosen font can draw Ethiopic script (Ge'ez) if Amharic is planned; check `assets/fonts` and fall back to a system font.
- Layouts must not depend on English text length (see NFR-09 for text scaling).

## Done when
- No hard-coded user-facing string is left in `lib/ui/screens/`, and a second language file can be added without code changes.
EOF

echo "Done. See them at https://github.com/$REPO/issues?q=label%3Anon-functional"
