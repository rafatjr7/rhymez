import 'package:alaa_core/alaa_core.dart';
import 'package:test/test.dart';

void main() {
  group('songMatches', () {
    test('accepts the same artist and title', () {
      expect(
        songMatches(
          artist: 'Motive',
          title: 'Ya Salem',
          hitArtist: 'Motive',
          hitTitle: 'Ya Salem',
        ),
        isTrue,
      );
    });

    test('ignores case and punctuation', () {
      expect(
        songMatches(
          artist: 'AC/DC',
          title: 'Ya Salem',
          hitArtist: 'ac dc',
          hitTitle: 'Ya, Salem!',
        ),
        isTrue,
      );
    });

    test('allows extra words on the hit title', () {
      expect(
        songMatches(
          artist: 'Motive',
          title: 'Ya Salem',
          hitArtist: 'Motive',
          hitTitle: 'Ya Salem (feat. Nabil)',
        ),
        isTrue,
      );
    });

    test('rejects a different artist', () {
      expect(
        songMatches(
          artist: 'Motive',
          title: 'Ya Salem',
          hitArtist: 'Motive',
          hitTitle: 'Ya Salem',
        ),
        isTrue,
      );
      expect(
        songMatches(
          artist: 'Motive',
          title: 'Ya Salem',
          hitArtist: 'Cheb Khaled',
          hitTitle: 'Ya Salem',
        ),
        isFalse,
      );
    });

    test('rejects a song whose name merely contains the title', () {
      expect(
        songMatches(
          artist: 'Motive',
          title: 'Song',
          hitArtist: 'Motive',
          hitTitle: 'Sonnet',
        ),
        isFalse,
      );
    });

    test('rejects a remix as the original', () {
      expect(
        songMatches(
          artist: 'Motive',
          title: 'Ya Salem',
          hitArtist: 'Motive',
          hitTitle: 'Ya Salem Remix',
        ),
        isFalse,
      );
    });

    test('rejects a live take as the original', () {
      expect(
        songMatches(
          artist: 'Motive',
          title: 'Ya Salem',
          hitArtist: 'Motive',
          hitTitle: 'Ya Salem (Live)',
        ),
        isFalse,
      );
    });

    test('allows a live take when the video asks for it', () {
      expect(
        songMatches(
          artist: 'Motive',
          title: 'Ya Salem Live',
          hitArtist: 'Motive',
          hitTitle: 'Ya Salem (Live)',
        ),
        isTrue,
      );
    });

    test('rejects empty names', () {
      expect(
        songMatches(
          artist: '',
          title: 'Ya Salem',
          hitArtist: 'Motive',
          hitTitle: 'Ya Salem',
        ),
        isFalse,
      );
      expect(
        songMatches(
          artist: 'Motive',
          title: 'Ya Salem',
          hitArtist: '',
          hitTitle: '',
        ),
        isFalse,
      );
    });
  });
}
