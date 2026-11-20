/// Cache keys — so a second scan asks the network for nothing.
///
/// Two different kinds of key live here:
///
///   * lookup keys, built from artist/album/title/duration, for the artwork and
///     lyrics a track already has. The same song found twice must hit the same
///     cache entry, so the parts are normalised before hashing.
///   * a content hash, for telling two copies of the same file apart when
///     importing.
library;

import 'package:crypto/crypto.dart';

/// The cache key for a track's artwork.
String artworkCacheKey({
  required String artist,
  required String album,
  required String title,
}) {
  final key = [
    'artwork',
    _normalizePart(artist),
    _normalizePart(album),
    _normalizePart(title),
  ].join('|');
  return _hash(key);
}

/// The cache key for a track's lyrics.
///
/// [duration] is bucketed rather than exact: the same song reported as 3:58 by
/// one tagger and 4:01 by another must land on the same key.
String lyricsCacheKey({
  required String artist,
  required String title,
  required Duration duration,
  Duration tolerance = const Duration(seconds: 5),
}) {
  final key = [
    'lyrics',
    _normalizePart(artist),
    _normalizePart(title),
    _durationBucket(duration, tolerance),
  ].join('|');
  return _hash(key);
}

/// A hash of the bytes themselves, used to skip files already imported.
String contentHash(List<int> bytes) => sha256.convert(bytes).toString();

String _hash(String value) => sha256.convert(value.codeUnits).toString();

String _normalizePart(String value) => value
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

int _durationBucket(Duration duration, Duration tolerance) {
  final step = tolerance.inMilliseconds <= 0 ? 1000 : tolerance.inMilliseconds;
  return (duration.inMilliseconds / step).round();
}
