import 'package:flutter/foundation.dart';

/// Mediates between the player's music toggle and native overlay mute requests.
final class BgmArbiter {
  BgmArbiter();

  static final BgmArbiter shared = BgmArbiter();

  final ValueNotifier<bool> _activeState = ValueNotifier<bool>(false);
  final Set<Object> _muteHolders = <Object>{};
  bool _userEnabled = false;

  ValueListenable<bool> get activeState => _activeState;
  bool get userAllowsPlayback => _userEnabled;
  bool get isMutedByOverlay => _muteHolders.isNotEmpty;

  void setUserPreference(bool allowed) {
    _userEnabled = allowed;
    _recompute();
  }

  void acquireMute(Object holder) {
    if (_muteHolders.add(holder)) {
      _recompute();
    }
  }

  void releaseMute(Object holder) {
    if (_muteHolders.remove(holder)) {
      _recompute();
    }
  }

  void _recompute() {
    final next = _userEnabled && _muteHolders.isEmpty;
    if (_activeState.value != next) {
      _activeState.value = next;
    }
  }
}
