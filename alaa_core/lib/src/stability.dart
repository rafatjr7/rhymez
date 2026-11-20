/// The transfer-stability rule.
///
/// A file that is still being copied changes size. Importing a half-written
/// MP3 gives you a track that plays for ninety seconds and then stops, and the
/// fix is to wait until the size stops moving before touching the file.
///
/// The rule is a pure function so it can be tested without a filesystem: the
/// caller supplies the two observations and the tick counter.
library;

/// Whether a file has stopped growing.
///
/// [previousSize] is the size seen at the start of the current unchanged run,
/// [currentSize] the size now, and [elapsedTicks] how many polling intervals
/// have passed since that run began.
bool isTransferStable({
  required int? previousSize,
  required int currentSize,
  required int elapsedTicks,
  int requiredTicks = 2,
}) {
  if (previousSize == null) return false;
  if (previousSize != currentSize) return false;
  return elapsedTicks >= requiredTicks;
}

/// Watches files across polls and reports which ones have settled.
///
/// Ticks are supplied by the caller so no clock is needed here, and the tracker
/// keeps no state beyond the last size seen per path.
class TransferStabilityTracker {
  TransferStabilityTracker({this.requiredTicks = 2});

  /// How many ticks a file must hold the same size for before it is stable.
  final int requiredTicks;

  final Map<String, _SizeSample> _samples = {};

  /// Records a new observation of [path] and reports whether it is stable now.
  bool observe(String path, int size, {required int tick}) {
    final previous = _samples[path];
    if (previous == null || previous.size != size) {
      // First sighting, or the file grew: the clock starts again from here.
      _samples[path] = _SizeSample(size, tick);
      return false;
    }
    final stable = isTransferStable(
      previousSize: previous.size,
      currentSize: size,
      elapsedTicks: tick - previous.tick,
      requiredTicks: requiredTicks,
    );
    return stable;
  }

  /// The size last seen for [path], or null if it has never been seen.
  int? lastSize(String path) => _samples[path]?.size;

  /// Drops the history for [path], e.g. once it has been imported.
  void forget(String path) => _samples.remove(path);

  /// Drops every observation.
  void clear() => _samples.clear();
}

class _SizeSample {
  const _SizeSample(this.size, this.tick);

  final int size;
  final int tick;
}
