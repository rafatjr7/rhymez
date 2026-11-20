import 'package:alaa_core/alaa_core.dart';
import 'package:test/test.dart';

void main() {
  group('findSidecars — named after the track', () {
    test('pairs a track with its lyrics and poster', () {
      final match = findSidecars(
        siblingNames: [
          'The Thin Ice.mp3',
          'The Thin Ice.lrc',
          'The Thin Ice.jpg',
        ],
        audioName: 'The Thin Ice.mp3',
      );
      expect(match, isNotNull);
      expect(match!.lyricsFileName, 'The Thin Ice.lrc');
      expect(match.lyricsKind, SidecarKind.syncedLyrics);
      expect(match.artworkFileName, 'The Thin Ice.jpg');
      expect(match.artworkSource, SidecarSource.trackName);
    });

    test('matches case-insensitively', () {
      final match = findSidecars(
        siblingNames: ['the thin ice.lrc'],
        audioName: 'The Thin Ice.mp3',
      );
      expect(match!.lyricsFileName, 'the thin ice.lrc');
    });

    test('prefers a synced .lrc over a plain .txt', () {
      final match = findSidecars(
        siblingNames: ['Song.txt', 'Song.lrc'],
        audioName: 'Song.mp3',
      );
      expect(match!.lyricsFileName, 'Song.lrc');
      expect(match.lyricsKind, SidecarKind.syncedLyrics);
    });

    test('falls back to a plain .txt when there is no .lrc', () {
      final match = findSidecars(
        siblingNames: ['Song.txt'],
        audioName: 'Song.mp3',
      );
      expect(match!.lyricsFileName, 'Song.txt');
      expect(match.lyricsKind, SidecarKind.plainLyrics);
    });

    test('accepts png artwork', () {
      final match = findSidecars(
        siblingNames: ['Song.png'],
        audioName: 'Song.mp3',
      );
      expect(match!.artworkFileName, 'Song.png');
    });

    test('never pairs a track with another track\'s sidecar', () {
      final match = findSidecars(
        siblingNames: ['Other Song.lrc'],
        audioName: 'Song.mp3',
      );
      expect(match, isNull);
    });

    test('ignores the audio file itself', () {
      final match = findSidecars(
        siblingNames: ['Song.mp3'],
        audioName: 'Song.mp3',
      );
      expect(match, isNull);
    });
  });

  group('findSidecars — track number on one side only', () {
    test('pairs "01 Song.mp3" with "Song.lrc"', () {
      final match = findSidecars(
        siblingNames: ['01 Song.mp3', 'Song.lrc'],
        audioName: '01 Song.mp3',
      );
      expect(match!.lyricsFileName, 'Song.lrc');
    });

    test('pairs "Song.mp3" with "01 Song.jpg"', () {
      final match = findSidecars(
        siblingNames: ['Song.mp3', '01 Song.jpg'],
        audioName: 'Song.mp3',
      );
      expect(match!.artworkFileName, '01 Song.jpg');
    });

    test('refuses an ambiguous loose match', () {
      final match = findSidecars(
        siblingNames: ['Song.mp3', '01 Song.lrc', '02 Song.lrc'],
        audioName: 'Song.mp3',
      );
      expect(match, isNull);
    });
  });

  group('findSidecars — folder and album artwork', () {
    test('falls back to cover.jpg for the whole folder', () {
      final match = findSidecars(
        siblingNames: ['cover.jpg', 'Song.mp3'],
        audioName: 'Song.mp3',
      );
      expect(match!.artworkFileName, 'cover.jpg');
      expect(match.artworkSource, SidecarSource.folder);
    });

    test('accepts folder.jpg and front.jpg', () {
      expect(
        findSidecars(siblingNames: ['folder.png'], audioName: 'Song.mp3')!
            .artworkFileName,
        'folder.png',
      );
      expect(
        findSidecars(siblingNames: ['front.jpg'], audioName: 'Song.mp3')!
            .artworkFileName,
        'front.jpg',
      );
    });

    test('uses artwork named after the album', () {
      final match = findSidecars(
        siblingNames: ['The Wall.jpg', 'Song.mp3'],
        audioName: 'Song.mp3',
        album: 'The Wall',
      );
      expect(match!.artworkFileName, 'The Wall.jpg');
      expect(match.artworkSource, SidecarSource.albumName);
    });

    test('prefers the track\'s own poster over the folder cover', () {
      final match = findSidecars(
        siblingNames: ['cover.jpg', 'Song.jpg', 'Song.mp3'],
        audioName: 'Song.mp3',
      );
      expect(match!.artworkFileName, 'Song.jpg');
      expect(match.artworkSource, SidecarSource.trackName);
    });

    test('prefers album artwork over the generic folder cover', () {
      final match = findSidecars(
        siblingNames: ['cover.jpg', 'The Wall.jpg', 'Song.mp3'],
        audioName: 'Song.mp3',
        album: 'The Wall',
      );
      expect(match!.artworkFileName, 'The Wall.jpg');
    });
  });

  group('findSidecars — nothing found', () {
    test('returns null so the online lookups can run', () {
      final match = findSidecars(
        siblingNames: ['Other.mp3', 'notes.txt'],
        audioName: 'Song.mp3',
      );
      expect(match, isNull);
    });

    test('returns null for an empty folder', () {
      expect(findSidecars(siblingNames: [], audioName: 'Song.mp3'), isNull);
    });
  });
}
