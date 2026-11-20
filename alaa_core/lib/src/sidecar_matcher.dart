/// Finding the files that belong to a track: its lyrics and its poster.
///
/// The rule is simple and it is the whole product: a file whose name matches
/// the track's name belongs to that track. `The Thin Ice.mp3` is paired with
/// `The Thin Ice.lrc` and `The Thin Ice.jpg`; a folder-level `cover.jpg`
/// belongs to everything in that folder.
///
/// Matching is case-insensitive, because a phone that copied a folder off a
/// Windows machine will have mixed-case names the moment you touch them.
library;

import 'filename_parser.dart';

/// What kind of sidecar was found.
enum SidecarKind {
  /// A `.lrc` file — timed lyrics.
  syncedLyrics,

  /// A `.txt` file — plain lyrics with no timing.
  plainLyrics,

  /// An image file — the poster.
  artwork,
}

/// Where a poster came from, in order of trust.
enum SidecarSource {
  /// Named exactly like the track: `The Thin Ice.jpg`.
  trackName,

  /// Named after the album: `The Wall.jpg`.
  albumName,

  /// The folder's own cover: `cover.jpg`, `folder.jpg`, `front.jpg`.
  folder,
}

/// The sidecars found for one track.
class SidecarMatch {
  const SidecarMatch({
    this.lyricsFileName,
    this.lyricsKind,
    this.artworkFileName,
    this.artworkSource,
  });

  final String? lyricsFileName;
  final SidecarKind? lyricsKind;
  final String? artworkFileName;
  final SidecarSource? artworkSource;

  bool get hasLyrics => lyricsFileName != null;
  bool get hasArtwork => artworkFileName != null;
  bool get isEmpty => !hasLyrics && !hasArtwork;

  @override
  String toString() =>
      'SidecarMatch(lyrics: $lyricsFileName, artwork: $artworkFileName)';
}

/// Extensions that count as artwork.
const Set<String> artworkExtensions = {'jpg', 'jpeg', 'png', 'webp', 'gif'};

/// Extensions that count as lyrics.
const Set<String> lyricsExtensions = {'lrc', 'txt'};

/// Names that mean "the artwork for this whole folder".
const Set<String> folderArtworkNames = {
  'cover',
  'folder',
  'front',
  'albumart',
  'album',
  'albumartwork',
  'thumb',
  'artwork',
};

/// Searches [siblingNames] — the names of the other files in the same
/// directory — for the lyrics and poster belonging to [audioName].
///
/// Returns null when the track has no sidecars at all, which is the signal that
/// the online artwork and lyrics lookups should run.
SidecarMatch? findSidecars({
  required List<String> siblingNames,
  required String audioName,
  String? album,
}) {
  final audioStem = stripAudioExtension(audioName).trim();
  if (audioStem.isEmpty) return null;

  final siblings = siblingNames
      .where((name) => name.toLowerCase() != audioName.toLowerCase())
      .toList();

  String? lyricsFile;
  SidecarKind? lyricsKind;
  String? artworkFile;
  SidecarSource? artworkSource;

  // 1. Exact stem match — the track's own name.
  final exact = siblings
      .where(
        (name) => _stemOf(name).toLowerCase() == audioStem.toLowerCase(),
      )
      .toList();

  for (final name in exact) {
    final extension = _extensionOf(name).toLowerCase();
    if (extension == 'lrc') {
      lyricsFile = name;
      lyricsKind = SidecarKind.syncedLyrics;
    } else if (extension == 'txt' && lyricsKind != SidecarKind.syncedLyrics) {
      lyricsFile = name;
      lyricsKind = SidecarKind.plainLyrics;
    }
  }
  for (final name in exact) {
    if (artworkExtensions.contains(_extensionOf(name).toLowerCase())) {
      artworkFile = name;
      artworkSource = SidecarSource.trackName;
      break;
    }
  }

  // 2. A track number on one side only — `01 The Thin Ice.mp3` with
  //    `The Thin Ice.lrc` beside it. Only accepted when it is unambiguous.
  if (lyricsFile == null || artworkFile == null) {
    final strippedAudio = _stripLeadingNumber(audioStem);
    final loose = siblings
        .where((name) {
          final stem = _stemOf(name);
          final stripped = _stripLeadingNumber(stem);
          if (stripped.isEmpty) return false;
          if (stripped.toLowerCase() != strippedAudio.toLowerCase()) {
            return false;
          }
          final audioHadNumber =
              strippedAudio.toLowerCase() != audioStem.toLowerCase();
          final siblingHadNumber = stripped.toLowerCase() != stem.toLowerCase();
          return audioHadNumber != siblingHadNumber;
        })
        .where((name) => !exact.contains(name))
        .toList();
    if (loose.length == 1) {
      final name = loose.first;
      final extension = _extensionOf(name).toLowerCase();
      if (lyricsFile == null && extension == 'lrc') {
        lyricsFile = name;
        lyricsKind = SidecarKind.syncedLyrics;
      } else if (lyricsFile == null && extension == 'txt') {
        lyricsFile = name;
        lyricsKind = SidecarKind.plainLyrics;
      } else if (artworkFile == null &&
          artworkExtensions.contains(extension)) {
        artworkFile = name;
        artworkSource = SidecarSource.trackName;
      }
    }
  }

  // 3. Artwork named after the album.
  if (artworkFile == null && album != null && album.trim().isNotEmpty) {
    final albumStem = album.trim().toLowerCase();
    final named = siblings.where(
      (name) =>
          _stemOf(name).toLowerCase() == albumStem &&
          artworkExtensions.contains(_extensionOf(name).toLowerCase()),
    );
    if (named.isNotEmpty) {
      artworkFile = named.first;
      artworkSource = SidecarSource.albumName;
    }
  }

  // 4. The folder's own cover.
  if (artworkFile == null) {
    final cover = siblings.where(
      (name) =>
          folderArtworkNames.contains(_stemOf(name).toLowerCase()) &&
          artworkExtensions.contains(_extensionOf(name).toLowerCase()),
    );
    if (cover.isNotEmpty) {
      artworkFile = cover.first;
      artworkSource = SidecarSource.folder;
    }
  }

  if (lyricsFile == null && artworkFile == null) return null;
  return SidecarMatch(
    lyricsFileName: lyricsFile,
    lyricsKind: lyricsKind,
    artworkFileName: artworkFile,
    artworkSource: artworkSource,
  );
}

/// The name of a file without its extension.
String _stemOf(String fileName) {
  final dot = fileName.lastIndexOf('.');
  if (dot <= 0) return fileName;
  return fileName.substring(0, dot);
}

String _extensionOf(String fileName) {
  final dot = fileName.lastIndexOf('.');
  if (dot <= 0 || dot == fileName.length - 1) return '';
  return fileName.substring(dot + 1);
}

String _stripLeadingNumber(String stem) {
  return stem.replaceFirst(RegExp(r'^\d{1,3}\s*[-.)\]]*\s*'), '').trim();
}
