import 'package:alaa_core/alaa_core.dart';
import 'package:test/test.dart';

void main() {
  group('parseFilename — artist and title', () {
    test('reads "Artist - Title"', () {
      final guess = parseFilename('Pink Floyd - The Thin Ice.mp3');
      expect(guess.artist, 'Pink Floyd');
      expect(guess.title, 'The Thin Ice');
      expect(guess.trackNumber, isNull);
    });

    test('reads "NN - Artist - Title"', () {
      final guess = parseFilename('03 - Pink Floyd - The Thin Ice.mp3');
      expect(guess.trackNumber, 3);
      expect(guess.artist, 'Pink Floyd');
      expect(guess.title, 'The Thin Ice');
    });

    test('reads "NN Title"', () {
      final guess = parseFilename('07 The Thin Ice.mp3');
      expect(guess.trackNumber, 7);
      expect(guess.artist, isNull);
      expect(guess.title, 'The Thin Ice');
    });

    test('reads "NN. Title"', () {
      final guess = parseFilename('07. The Thin Ice.mp3');
      expect(guess.trackNumber, 7);
      expect(guess.title, 'The Thin Ice');
    });

    test('reads a title on its own', () {
      final guess = parseFilename('The Thin Ice.m4a');
      expect(guess.artist, isNull);
      expect(guess.title, 'The Thin Ice');
    });

    test('splits at the first separator only', () {
      final guess = parseFilename('Artist - Title - Live at Pompeii.mp3');
      expect(guess.artist, 'Artist');
      expect(guess.title, 'Title - Live at Pompeii');
    });

    test('handles en and em dashes', () {
      expect(parseFilename('Artist – Title.mp3').artist, 'Artist');
      expect(parseFilename('Artist — Title.mp3').title, 'Title');
    });

    test('turns underscores into spaces', () {
      final guess = parseFilename('Pink_Floyd_-_The_Thin_Ice.mp3');
      expect(guess.artist, 'Pink Floyd');
      expect(guess.title, 'The Thin Ice');
    });

    test('does not mistake a number in a title for a track number', () {
      final guess = parseFilename('24 Hours.m4a');
      expect(guess.trackNumber, isNull);
      expect(guess.title, '24 Hours');
    });

    test('keeps a year-like title intact', () {
      final guess = parseFilename('1979.mp3');
      expect(guess.trackNumber, isNull);
      expect(guess.title, '1979');
    });

    test('handles a name with no extension', () {
      final guess = parseFilename('Artist - Title');
      expect(guess.artist, 'Artist');
      expect(guess.title, 'Title');
    });

    test('does not strip an extension it does not know', () {
      final guess = parseFilename('Artist - Title.mkv');
      expect(guess.title, 'Title.mkv');
    });
  });

  group('parseFilename — noise tags', () {
    test('strips a trailing official-video tag', () {
      final guess = parseFilename('Artist - Title (Official Video).mp3');
      expect(guess.title, 'Title');
      expect(guess.removedTags, contains('Official Video'));
    });

    test('strips several trailing tags', () {
      final guess = parseFilename('Artist - Title (Official Video) [HD].mp3');
      expect(guess.title, 'Title');
      expect(guess.removedTags, hasLength(2));
    });

    test('keeps a tag that carries meaning', () {
      final guess = parseFilename('Artist - Title (Acoustic Version).mp3');
      expect(guess.title, 'Title (Acoustic Version)');
      expect(guess.removedTags, isEmpty);
    });

    test('keeps a bracketed part of the title', () {
      final guess = parseFilename('Artist - Song [Part 2].mp3');
      expect(guess.title, 'Song [Part 2]');
    });
  });

  group('parseFilename — artist cleanup', () {
    test('drops the YouTube channel suffix', () {
      expect(parseFilename('Motive - Topic - Song.mp3').artist, 'Motive');
    });

    test('drops a VEVO suffix', () {
      expect(parseFilename('ArtistVEVO - Song.mp3').artist, 'Artist');
    });

    test('tidies whitespace', () {
      expect(parseFilename('Artist   Name - Song.mp3').artist, 'Artist Name');
    });
  });

  group('splitFeaturedArtists', () {
    test('splits on feat.', () {
      final parts = splitFeaturedArtists('Motive feat. Someone');
      expect(parts.primary, 'Motive');
      expect(parts.featured, ['Someone']);
    });

    test('splits on ft without a dot', () {
      final parts = splitFeaturedArtists('Motive ft Someone');
      expect(parts.primary, 'Motive');
      expect(parts.featured, ['Someone']);
    });

    test('splits on featuring', () {
      final parts = splitFeaturedArtists('Motive featuring Someone');
      expect(parts.featured, ['Someone']);
    });

    test('keeps an ampersand inside one artist', () {
      final parts = splitFeaturedArtists('Simon & Garfunkel');
      expect(parts.primary, 'Simon & Garfunkel');
      expect(parts.featured, isEmpty);
    });

    test('keeps an ampersand inside a featured name', () {
      final parts = splitFeaturedArtists('Artist feat. Simon & Garfunkel');
      expect(parts.featured, ['Simon & Garfunkel']);
    });

    test('splits several featured names on commas', () {
      final parts = splitFeaturedArtists('Artist feat. One, Two');
      expect(parts.featured, ['One', 'Two']);
    });

    test('splits a plain comma list into artists', () {
      final parts = splitFeaturedArtists(
        'Jazeek, Luciano, Miksu & Macloud',
      );
      expect(parts.primary, 'Jazeek');
      expect(parts.featured, ['Luciano', 'Miksu & Macloud']);
    });

    test('keeps a duo together inside a comma list', () {
      final parts = splitFeaturedArtists('Miksu & Macloud, Jazeek');
      expect(parts.primary, 'Miksu & Macloud');
      expect(parts.featured, ['Jazeek']);
    });

    test('one name with no comma stays one artist', () {
      final parts = splitFeaturedArtists('Jazeek');
      expect(parts.primary, 'Jazeek');
      expect(parts.featured, isEmpty);
    });
  });

  group('artistGroupKey', () {
    test('groups the same name written differently', () {
      expect(artistGroupKey('Motive'), artistGroupKey('MOTIVE'));
      expect(artistGroupKey('Motive'), artistGroupKey(' motive '));
      expect(artistGroupKey('Motive'), artistGroupKey('Motive!'));
    });

    test('treats & and and as the same', () {
      expect(
        artistGroupKey('Simon & Garfunkel'),
        artistGroupKey('Simon and Garfunkel'),
      );
    });

    test('keeps different artists apart', () {
      expect(artistGroupKey('Motive'), isNot(artistGroupKey('Motiv')));
    });
  });

  group('parseFilename — confidence', () {
    test('an artist and title is trusted enough not to need review', () {
      expect(
        parseFilename('Artist - Title.mp3').confidence,
        greaterThanOrEqualTo(MatchResult.reviewThreshold),
      );
    });

    test('a title on its own is not trusted — no artist is known', () {
      final guess = parseFilename('Just A Title.mp3');
      expect(guess.confidence, lessThan(MatchResult.reviewThreshold));
    });

    test('a guess is marked as filename-derived', () {
      expect(
        parseFilename('Artist - Title.mp3').toMetadata().source,
        MetadataSource.filename,
      );
    });
  });
}
