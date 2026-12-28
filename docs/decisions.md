2026-11-12 - Roles: Person 1 = anansi-sime (E1, U1, A1), Person 2 = TsiOnshime (E2, U2, A2), Person 3 = venusiabiruk (E3, U3, A3).

2026-11-20 - Contract wins over the person briefs: constant names, toJson, positional TurnResult, paths, Phase/GameMode/GameSnapshot all follow sections 1-8 (S-03 items 1-9, 11).
2026-11-20 - FirstMove is { alternate, human, ai }; game 1 of alternate is random; two-player always alternates.
2026-11-20 - Stores gain StatsStore.lastFirstPlayer/setLastFirstPlayer/reset and SoundService.setEnabled; SettingsStore gains music, haptics, animation speed and board theme.
2026-11-20 - Weights file uses the section 6 schema; manifest.json (useNetworkForMaster, gates) added to the contract.
2026-11-20 - AiService is abstract in ai_service.dart; LevelConfig/configFor in levels.dart; random rate is an integer percent.
2026-11-20 - Dart depth-8 minimax target is under 50 ms; measure on a cheap Android phone before adding an isolate.
2026-11-20 - Each owner pushes their own day-1 stubs; Person 1 pushes types, turn.dart, engine.dart.
2026-11-20 - Defaults confirmed (S-04): sowing cap 1000, turn cap 300, draw 24-24, 400-game pass marks, network 14-128-128, DAgger, timings lift 200 / sow 30-220 / capture 450 ms, 600 ms think time.
2026-11-20 - Master uses the network alone when its gate passed, else depth-8 minimax; AI search runs in an isolate only if the cheap-phone speed test shows stutter.
2026-11-20 - UI additions agreed (S-05): BoardView speed/theme/skip, GameController setPaused/restartGame, screens splash/opponent select/pause/how to play, landscape only, bundled fonts, haptics via HapticFeedback.
2026-11-20 - Out of scope for v1: other languages and language picker, hints, undo, pass-the-phone screen.
2026-11-20 - Rules Spec items all marked Frozen (docs/rules_spec.md, I-03).
2026-12-12 - Level marks (S-08, python3 engine_python/ai/evaluate.py --levels, 400 games each, levels as configFor): Novice greedy~50 beats random 77.9% (need 70, ok); Amateur minimax:4~10 beats Novice 96.5% (need 90, ok); Master minimax:8 beats Amateur 89.2% (need 90, short; 90.2% with seed 1000). Speed on a cheap phone: not measured yet (A1-05).

2026-12-20 - Speed on a cheap phone (A1-05, Samsung Galaxy S7 Edge SM-G935K, Android 8.0, release build, 60 positions): depth 4 average 2.0 ms, median 1.0 ms, slowest 19.0 ms; depth 8 average 12.1 ms, median 5.8 ms, slowest 86.6 ms (1760 steps per move). Average is under the 50 ms target, the slowest single move is over it. Isolate: not added for v1 (the 600 ms think time hides it); revisit only if playtests show stutter.

YYYY-MM-DD - Cold start (issue #123). Device: Samsung Galaxy S7 Edge SM-G935K, Android 8.0. Flutter: TODO. Commit: TODO. Median of 5 runs: first frame TODO ms (`flutter run --profile --trace-startup`, field timeToFirstFrameRasterizedMicros in build/start_up_info.json, counted from engine start); icon tap to Home drawn TODO ms (release build, app force-stopped, `adb shell screenrecord`, frames counted at 30 fps, includes the 1.5 s minimum splash). The android folder is not in git: run `flutter create --platforms=android .` in app_flutter first.
