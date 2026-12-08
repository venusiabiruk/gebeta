import 'package:flutter/services.dart';

typedef HapticCall = Future<void> Function();

/// Haptics through Flutter's own HapticFeedback (no extra package).
///
/// Only a tap and a capture vibrate. Sowing happens too often.
class HapticsService {
  HapticsService({HapticCall? selectionClick, HapticCall? mediumImpact})
      : _selectionClick = selectionClick ?? HapticFeedback.selectionClick,
        _mediumImpact = mediumImpact ?? HapticFeedback.mediumImpact;

  final HapticCall _selectionClick;
  final HapticCall _mediumImpact;
  bool _enabled = true; // the Haptics setting

  void setEnabled(bool value) => _enabled = value;

  /// A tap on a hole.
  Future<void> tap() => _run(_selectionClick);

  /// A capture happened.
  Future<void> capture() => _run(_mediumImpact);

  Future<void> _run(HapticCall call) async {
    if (!_enabled) return;
    try {
      await call();
    } catch (_) {
      // A phone without a vibration motor is fine.
    }
  }
}
