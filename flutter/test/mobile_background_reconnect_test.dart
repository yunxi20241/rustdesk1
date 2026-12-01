import 'dart:ui' show AppLifecycleState;

import 'package:flutter_hbb/utils/mobile_background_reconnect.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
      'defers transient disconnects while backgrounded and triggers reconnect on resume',
      () {
    var now = DateTime(2026, 12, 1, 22, 0, 0);
    final tracker = MobileBackgroundReconnect(now: () => now);

    expect(
      MobileBackgroundReconnect.isBackgroundLifecycleState(
          AppLifecycleState.paused),
      isTrue,
    );
    expect(
      MobileBackgroundReconnect.isBackgroundLifecycleState(
          AppLifecycleState.hidden),
      isTrue,
    );
    expect(
      MobileBackgroundReconnect.isBackgroundLifecycleState(
          AppLifecycleState.inactive),
      isFalse,
    );

    // Healthy session across background -> resume must not reconnect.
    tracker.onBackgrounded();
    expect(tracker.onResumed(), isFalse);

    // Background restarting-show or DNS lookup failure must defer and reconnect on resume.
    tracker.onBackgrounded();
    expect(
      tracker.shouldDeferInBackground(
        type: 'restarting-show',
        title: 'Connecting...',
        text: 'Connection in progress. Please wait.',
      ),
      isTrue,
    );
    expect(
      tracker.shouldDeferInBackground(
        type: 'error',
        title: 'Connection Error',
        text:
            'failed to lookup address information: No address associated with hostname',
      ),
      isTrue,
    );
    expect(tracker.onResumed(), isTrue);
    expect(tracker.onResumed(), isFalse);
  });

  test('does not defer permanent or manual disconnect errors in background',
      () {
    final tracker = MobileBackgroundReconnect();
    tracker.onBackgrounded();

    expect(
      tracker.shouldDeferInBackground(
        type: 'error',
        title: 'Connection Error',
        text: 'Closed manually by the peer',
      ),
      isFalse,
    );
    expect(
      tracker.shouldDeferInBackground(
        type: 'error',
        title: 'Connection Error',
        text: 'Incoming only mode',
      ),
      isFalse,
    );
    expect(tracker.onResumed(), isFalse);
  });

  test(
      'auto-retries transient DNS failure shortly after resume when previously connected',
      () {
    var now = DateTime(2026, 12, 1, 22, 0, 0);
    final tracker = MobileBackgroundReconnect(
      now: () => now,
      resumeAutoRetryGrace: const Duration(seconds: 15),
    );

    tracker.onBackgrounded();
    expect(tracker.onResumed(), isFalse);

    expect(
      tracker.shouldAutoRetryAfterResume(
        type: 'error',
        title: 'Connection Error',
        text:
            'failed to lookup address information: No address associated with hostname',
        hadConnectedPeer: true,
      ),
      isTrue,
    );
    expect(
      tracker.shouldAutoRetryAfterResume(
        type: 'error',
        title: 'Connection Error',
        text:
            'failed to lookup address information: No address associated with hostname',
        hadConnectedPeer: false,
      ),
      isFalse,
    );

    // Once connection is restored, grace window clears.
    tracker.onConnectionRestored();
    expect(
      tracker.shouldAutoRetryAfterResume(
        type: 'error',
        title: 'Connection Error',
        text:
            'failed to lookup address information: No address associated with hostname',
        hadConnectedPeer: true,
      ),
      isFalse,
    );

    // Grace window expires after 15s.
    tracker.onBackgrounded();
    tracker.onResumed();
    now = now.add(const Duration(seconds: 16));
    expect(
      tracker.shouldAutoRetryAfterResume(
        type: 'error',
        title: 'Connection Error',
        text:
            'failed to lookup address information: No address associated with hostname',
        hadConnectedPeer: true,
      ),
      isFalse,
    );
  });
}
