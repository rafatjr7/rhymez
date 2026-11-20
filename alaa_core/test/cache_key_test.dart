import 'package:alaa_core/alaa_core.dart';
import 'package:test/test.dart';

void main() {
  group('artworkCacheKey', () {
    test('is stable for the same track', () {
      final first = artworkCacheKey(
        artist: 'Motive',
        album: 'Ahl Calam',
        title: 'Ya Salem',
      );
      final second = artworkCacheKey(
        artist: 'Motive',
        album: 'Ahl Calam',
        title: 'Ya Salem',
      );
      expect(first, second);
    });

    test('ignores case and punctuation', () {
      final first = artworkCacheKey(
        artist: 'Motive',
        album: 'Ahl Calam',
        title: 'Ya Salem',
      );
      final second = artworkCacheKey(
        artist: 'MOTIVE',
        album: 'ahl  calam',
        title: 'Ya, Salem!',
      );
      expect(first, second);
    });

    test('different albums are different tracks', () {
      final first = artworkCacheKey(
        artist: 'A',
        album: 'One',
        title: 'Song',
      );
      final second = artworkCacheKey(
        artist: 'A',
        album: 'Two',
        title: 'Song',
      );
      expect(first, isNot(second));
    });
  });

  group('lyricsCacheKey', () {
    test('buckets near-equal durations onto one key', () {
      final first = lyricsCacheKey(
        artist: 'Motive',
        title: 'Ya Salem',
        duration: const Duration(minutes: 3, seconds: 59),
      );
      final second = lyricsCacheKey(
        artist: 'Motive',
        title: 'Ya Salem',
        duration: const Duration(minutes: 4, seconds: 1),
      );
      expect(first, second);
    });

    test('a different song is a different key', () {
      final first = lyricsCacheKey(
        artist: 'Motive',
        title: 'Ya Salem',
        duration: const Duration(minutes: 3),
      );
      final second = lyricsCacheKey(
        artist: 'Motive',
        title: 'Ya Hlel',
        duration: const Duration(minutes: 3),
      );
      expect(first, isNot(second));
    });

    test('a different artist is a different key', () {
      final first = lyricsCacheKey(
        artist: 'Motive',
        title: 'Song',
        duration: const Duration(minutes: 3),
      );
      final second = lyricsCacheKey(
        artist: 'Marwan Pablo',
        title: 'Song',
        duration: const Duration(minutes: 3),
      );
      expect(first, isNot(second));
    });
  });

  group('contentHash', () {
    test('the same bytes hash the same', () {
      expect(contentHash([1, 2, 3]), contentHash([1, 2, 3]));
    });

    test('different bytes hash differently', () {
      expect(contentHash([1, 2, 3]), isNot(contentHash([1, 2, 4])));
    });

    test('is a hex string', () {
      expect(contentHash([1, 2, 3]), matches(RegExp(r'^[0-9a-f]{64}$')));
    });
  });
}
