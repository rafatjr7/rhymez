/// Filename heuristics — what a name tells us when the file itself says nothing.
///
/// This is the fallback used when a track carries no usable embedded tags. It is
/// deliberately conservative: a filename is a guess, so every result carries a
/// confidence score and anything weak enough to be wrong is surfaced to a human
/// instead of being silently believed.
library;

import 'track.dart';

/// Extensions treated as audio when splitting a file name into a stem.
const Set<String> audioExtensions = {
  'mp3',
  'm4a',
  'm4b',
  'mp4',
  'aac',
  'flac',
  'ogg',
  'oga',
  'opus',
  'wav',
  'wma',
  'aiff',
  'aif',
  'mka',
};

/// An artist split into its primary name and the people featured on the track.
class ArtistParts {
  const ArtistParts({required this.primary, this.featured = const []});

  final String primary;
  final List<String> featured;

  bool get hasFeatured => featured.isNotEmpty;
}

/// A guess at what a filename is saying.
class FilenameGuess {
  const FilenameGuess({
    this.trackNumber,
    this.artist,
    this.title,
    this.featuredArtists = const [],
    this.removedTags = const [],
    this.confidence = 0,
  });

  final int? trackNumber;
  final String? artist;
  final String? title;
  final List<String> featuredArtists;

  /// Noise tags that were stripped from the title, e.g. `Official Video`.
  final List<String> removedTags;

  /// 0.0–1.0. Compared against [MatchResult.reviewThreshold].
  final double confidence;

  bool get hasArtist => artist != null && artist!.isNotEmpty;
  bool get hasTitle => title != null && title!.isNotEmpty;

  /// The guess as metadata, tagged as [MetadataSource.filename] so nothing
  /// downstream mistakes it for a fact read off the file.
  TrackMetadata toMetadata() => TrackMetadata(
    title: title,
    artist: artist,
    trackNumber: trackNumber,
    source: MetadataSource.filename,
  );

  @override
  String toString() =>
      'FilenameGuess(artist: $artist, title: $title, '
      'track: $trackNumber, confidence: ${confidence.toStringAsFixed(2)})';
}

/// Splits a file name into its stem, dropping a known audio extension.
String stripAudioExtension(String fileName) {
  final dot = fileName.lastIndexOf('.');
  if (dot <= 0 || dot == fileName.length - 1) return fileName;
  final extension = fileName.substring(dot + 1).toLowerCase();
  if (!audioExtensions.contains(extension)) return fileName;
  return fileName.substring(0, dot);
}

/// Parses a file name into a [FilenameGuess].
///
/// Recognises the shapes that actually turn up in music folders:
///   `01 - Artist - Title`   track number, artist, title
///   `Artist - Title`        artist, title
///   `01 Title`              track number, title
///   `Title`                 title only
FilenameGuess parseFilename(String fileName) {
  var stem = stripAudioExtension(fileName).trim();
  if (stem.isEmpty) return const FilenameGuess();

  stem = stem.replaceAll('_', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  final numberSplit = _splitTrackNumber(stem);
  stem = numberSplit.rest;

  final split = _splitArtistTitle(stem);
  final removedTags = <String>[];
  final title = stripNoiseTags(split.title, removedTags);

  final parts = split.artist == null
      ? null
      : splitFeaturedArtists(split.artist!);
  final artist = parts == null ? null : normalizeArtist(parts.primary);

  var confidence = 0.0;
  if (title.isNotEmpty) confidence += 0.40;
  if (artist != null && artist.isNotEmpty) confidence += 0.35;
  if (numberSplit.number != null) confidence += 0.10;
  if (split.artist != null) confidence += 0.05;
  if (removedTags.isNotEmpty) confidence += 0.05;
  if (confidence > 0.95) confidence = 0.95;

  return FilenameGuess(
    trackNumber: numberSplit.number,
    artist: artist,
    title: title.isEmpty ? null : title,
    featuredArtists: parts?.featured ?? const [],
    removedTags: removedTags,
    confidence: confidence,
  );
}

/// Cleans an artist name for display: whitespace tidied, channel suffixes
/// dropped.
String? normalizeArtist(String raw) {
  var value = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (value.isEmpty) return null;
  value = value.replaceAll(
    RegExp(r'\s*-\s*Topic$', caseSensitive: false),
    '',
  );
  value = value.replaceAll(RegExp(r'\s*VEVO$', caseSensitive: false), '');
  value = value.replaceAll(
    RegExp(r'^\s*Official\s+', caseSensitive: false),
    '',
  );
  value = value.trim();
  return value.isEmpty ? null : value;
}

/// The key used to group tracks under one artist page.
///
/// Case, punctuation and `&` vs `and` must not split one artist into two, so
/// `Motive`, `MOTIVE` and `Motive &` all land on the same key.
String artistGroupKey(String artist) {
  var value = artist.toLowerCase().trim();
  value = value.replaceAll('&', ' and ');
  value = value.replaceAll(
    RegExp(r'[^\p{L}\p{N}]+', unicode: true),
    ' ',
  );
  return value.replaceAll(RegExp(r'\s+'), ' ').trim();
}
/// Splits `Artist feat. Other` into its parts.
///
/// Only explicit feature markers split a name. `&` is left alone: `Simon &
/// Garfunkel` is one artist, while `Simon & Garfunkel feat. X` is two.
///
/// A plain comma list is a list of artists: `Jazeek, Luciano, Miksu & Macloud`
/// is three, with `Miksu & Macloud` still one name.
ArtistParts splitFeaturedArtists(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return const ArtistParts(primary: '');

  final match = RegExp(
    r'^(.*?)\s+(?:feat\.?|ft\.?|featuring)\s+(.+)$',
    caseSensitive: false,
  ).firstMatch(value);
  if (match != null) {
    final primary = match.group(1)!.trim();
    final featured = match
        .group(2)!
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    return ArtistParts(primary: primary, featured: featured);
  }

  if (value.contains(',')) {
    final parts = value
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.length > 1) {
      return ArtistParts(primary: parts.first, featured: parts.skip(1).toList());
    }
  }

  return ArtistParts(primary: value);
}
/// Removes trailing noise tags such as `(Official Video)` or `[HD]`.
String stripNoiseTags(String title, [List<String>? removed]) {
  var value = title.trim();
  var changed = true;
  while (changed) {
    changed = false;
    final match = RegExp(
      r'\s*[\(\[\{]([^\(\)\[\]\{\}]+)[\)\]\}]\s*$',
    ).firstMatch(value);
    if (match == null) break;
    if (!_isNoiseTag(match.group(1)!)) break;
    removed?.add(match.group(1)!.trim());
    value = value.substring(0, match.start).trim();
    changed = true;
  }
  return value;
}

const Set<String> _noiseTags = {
  'official',
  'official video',
  'official audio',
  'official music video',
  'official lyric video',
  'music video',
  'lyric video',
  'lyrics',
  'lyrics video',
  'audio',
  'audio only',
  'visualizer',
  'visualiser',
  'video',
  'hd',
  'hq',
  '4k',
  'mv',
  'remaster',
  'remastered',
  'explicit',
};

bool _isNoiseTag(String raw) {
  final normalized = raw
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return _noiseTags.contains(normalized);
}

({int? number, String rest}) _splitTrackNumber(String stem) {
  final separated = RegExp(
    r'^(\d{1,3})\s*[-.)\]]+\s*(.+)$',
  ).firstMatch(stem);
  if (separated != null) {
    return (number: int.tryParse(separated.group(1)!), rest: separated.group(2)!);
  }
  // Zero-padded only: `01 Title` is a track number, `24 Hours` is a title.
  final padded = RegExp(r'^(0\d{1,2})\s+(.+)$').firstMatch(stem);
  if (padded != null) {
    return (number: int.parse(padded.group(1)!), rest: padded.group(2)!);
  }
  return (number: null, rest: stem);
}

({String? artist, String title}) _splitArtistTitle(String stem) {
  final match = RegExp(r'^\s*(.+?)\s+[-–—]\s+(.+?)\s*$').firstMatch(stem);
  if (match == null) return (artist: null, title: stem);
  return (artist: match.group(1)!, title: match.group(2)!);
}
