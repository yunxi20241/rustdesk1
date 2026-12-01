import 'dart:ui' show AppLifecycleState;

/// Tracks mobile background/foreground transitions so transient network or DNS
/// drops while backgrounded defer error dialogs and auto-reconnect on resume.
class MobileBackgroundReconnect {
  final DateTime Function() _now;
  final Duration _resumeAutoRetryGrace;

  bool _backgrounded = false;
  bool _interruptedInBackground = false;
  DateTime? _resumeAutoRetryUntil;

  MobileBackgroundReconnect({
    DateTime Function()? now,
    Duration resumeAutoRetryGrace = const Duration(seconds: 15),
  })  : _now = now ?? DateTime.now,
        _resumeAutoRetryGrace = resumeAutoRetryGrace;

  static bool isBackgroundLifecycleState(AppLifecycleState state) {
    return state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden;
  }

  void onBackgrounded() {
    _backgrounded = true;
  }

  bool onResumed() {
    _backgrounded = false;
    _resumeAutoRetryUntil = _now().add(_resumeAutoRetryGrace);
    if (_interruptedInBackground) {
      _interruptedInBackground = false;
      return true;
    }
    return false;
  }

  bool shouldDeferInBackground({
    String? type,
    String? title,
    String? text,
  }) {
    if (!_backgrounded) {
      return false;
    }
    if (_isTransientInterruption(type: type, title: title, text: text)) {
      _interruptedInBackground = true;
      return true;
    }
    return false;
  }

  bool shouldAutoRetryAfterResume({
    String? type,
    String? title,
    String? text,
    required bool hadConnectedPeer,
  }) {
    if (!hadConnectedPeer || _resumeAutoRetryUntil == null) {
      return false;
    }
    if (!_now().isBefore(_resumeAutoRetryUntil!)) {
      _resumeAutoRetryUntil = null;
      return false;
    }
    if (type != 'error' || title != 'Connection Error') {
      return false;
    }
    final lower = (text ?? '').toLowerCase();
    return _resumeTransientErrorMarkers.any(lower.contains);
  }

  void onConnectionRestored() {
    _interruptedInBackground = false;
    _resumeAutoRetryUntil = null;
  }

  void reset() {
    _backgrounded = false;
    _interruptedInBackground = false;
    _resumeAutoRetryUntil = null;
  }

  static bool _isTransientInterruption({
    String? type,
    String? title,
    String? text,
  }) {
    if (type == 'restarting-show' && title == 'Connecting...') {
      return true;
    }
    if (type == 'relay-hint' || type == 'relay-hint2') {
      return true;
    }
    if (title == 'Connection Error') {
      final lower = (text ?? '').toLowerCase();
      return !_permanentErrorMarkers.any(lower.contains);
    }
    return false;
  }

  static const List<String> _permanentErrorMarkers = [
    'manually',
    'not allowed',
    'restricted',
    'incoming only',
    'mismatch',
    'not exist',
  ];

  static const List<String> _resumeTransientErrorMarkers = [
    'failed to lookup address information',
    'no address associated with hostname',
    'temporary failure in name resolution',
    'failed to resolve',
    'network is unreachable',
    'software caused connection abort',
  ];
}
