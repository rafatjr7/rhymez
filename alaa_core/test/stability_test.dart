import 'package:alaa_core/alaa_core.dart';
import 'package:test/test.dart';

void main() {
  group('isTransferStable', () {
    test('a file seen for the first time is not stable', () {
      expect(
        isTransferStable(previousSize: null, currentSize: 100, elapsedTicks: 3),
        isFalse,
      );
    });

    test('a file still growing is not stable', () {
      expect(
        isTransferStable(previousSize: 100, currentSize: 200, elapsedTicks: 3),
        isFalse,
      );
    });

    test('a file that held its size long enough is stable', () {
      expect(
        isTransferStable(previousSize: 100, currentSize: 100, elapsedTicks: 2),
        isTrue,
      );
    });

    test('a file that held its size for one tick is not stable yet', () {
      expect(
        isTransferStable(previousSize: 100, currentSize: 100, elapsedTicks: 1),
        isFalse,
      );
    });

    test('the required ticks can be raised', () {
      expect(
        isTransferStable(
          previousSize: 100,
          currentSize: 100,
          elapsedTicks: 2,
          requiredTicks: 3,
        ),
        isFalse,
      );
    });
  });

  group('TransferStabilityTracker', () {
    test('reports a file stable only after it stops growing', () {
      final tracker = TransferStabilityTracker(requiredTicks: 2);
      expect(tracker.observe('/a.mp3', 100, tick: 1), isFalse);
      expect(tracker.observe('/a.mp3', 200, tick: 2), isFalse);
      expect(tracker.observe('/a.mp3', 200, tick: 3), isFalse);
      expect(tracker.observe('/a.mp3', 200, tick: 4), isTrue);
    });

    test('a growing file never reports stable', () {
      final tracker = TransferStabilityTracker(requiredTicks: 1);
      expect(tracker.observe('/a.mp3', 100, tick: 1), isFalse);
      expect(tracker.observe('/a.mp3', 101, tick: 2), isFalse);
      expect(tracker.observe('/a.mp3', 102, tick: 3), isFalse);
    });

    test('tracks each path separately', () {
      final tracker = TransferStabilityTracker(requiredTicks: 1);
      tracker.observe('/a.mp3', 100, tick: 1);
      expect(tracker.observe('/b.mp3', 100, tick: 1), isFalse);
      expect(tracker.observe('/a.mp3', 100, tick: 2), isTrue);
    });

    test('remembers the last size seen', () {
      final tracker = TransferStabilityTracker();
      tracker.observe('/a.mp3', 42, tick: 1);
      expect(tracker.lastSize('/a.mp3'), 42);
      expect(tracker.lastSize('/missing.mp3'), isNull);
    });

    test('forgetting a path resets it', () {
      final tracker = TransferStabilityTracker(requiredTicks: 1);
      tracker.observe('/a.mp3', 100, tick: 1);
      tracker.forget('/a.mp3');
      expect(tracker.observe('/a.mp3', 100, tick: 2), isFalse);
    });
  });
}
