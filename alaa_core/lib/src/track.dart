/// Plain data shared by every Rhymez surface.
///
/// This file must not import Flutter or `dart:io`. Platform adapters
/// (`rhymez/`, the desktop CLI) read tags off disk and hand one of these DTOs
/// to `alaa_core`, which owns every decision about what to do with it.
library;

import 'dart:typed_data';

/// Where a piece of metadata came from, ordered by trust.
///
/// Trust matters because it decides whether the auto-detect pipeline is allowed
/// to overwrite a value. Manual input is authoritative forever.
enum MetadataSource {
  /// Nothing found.
  none,

  /// A human typed it. Authoritative — never auto-overwritten.
  manual,

  /// Read from the file by a platform adapter (`audiotags`).
  embeddedTag,

  /// Found in a sidecar file next to the audio.
  sidecar,

  /// Inferred from the filename. Lowest trust.
  filename,
}

/// A tag block read off a single audio file.
///
/// Field names deliberately match the common tag vocabulary (ID3, Vorbis,
/// MP4/atoms) so adapters can map their native shapes onto this directly.
class TrackMetadata {
  const TrackMetadata({
    this.title,
    this.artist,
    this.albumArtist,
    this.album,
    this.genre,
    this.year,
    this.trackNumber,
    this.trackTotal,
    this.discNumber,
    this.duration,
    this.embeddedArtwork,
    this.source = MetadataSource.none,
  });

  const TrackMetadata.empty()
    : title = null,
      artist = null,
      albumArtist = null,
      album = null,
      genre = null,
      year = null,
      trackNumber = null,
      trackTotal = null,
      discNumber = null,
      duration = null,
      embeddedArtwork = null,
      source = MetadataSource.none;

  final String? title;
  final String? artist;
  final String? albumArtist;
  final String? album;
  final String? genre;
  final int? year;
  final int? trackNumber;
  final int? trackTotal;
  final int? discNumber;
  final Duration? duration;

  /// Cover art embedded in the file, if any. This is the cheapest artwork
  /// source and should be preferred over any network lookup.
  final Uint8List? embeddedArtwork;

  final MetadataSource source;

  bool get isEmpty =>
      title == null &&
      artist == null &&
      album == null &&
      duration == null &&
      embeddedArtwork == null;

  TrackMetadata copyWith({
    String? title,
    String? artist,
    String? albumArtist,
    String? album,
    String? genre,
    int? year,
    int? trackNumber,
    int? trackTotal,
    int? discNumber,
    Duration? duration,
    Uint8List? embeddedArtwork,
    MetadataSource? source,
  }) {
    return TrackMetadata(
      title: title ?? this.title,
      artist: artist ?? this.artist,
      albumArtist: albumArtist ?? this.albumArtist,
      album: album ?? this.album,
      genre: genre ?? this.genre,
      year: year ?? this.year,
      trackNumber: trackNumber ?? this.trackNumber,
      trackTotal: trackTotal ?? this.trackTotal,
      discNumber: discNumber ?? this.discNumber,
      duration: duration ?? this.duration,
      embeddedArtwork: embeddedArtwork ?? this.embeddedArtwork,
      source: source ?? this.source,
    );
  }

  @override
  String toString() =>
      'TrackMetadata(artist: $artist, album: $album, title: $title, '
      'source: ${source.name})';
}

/// How a value for one track was arrived at.
class MatchResult {
  const MatchResult({
    required this.track,
    this.confidence = 0,
    this.reviewReason,
  });

  /// The resolved values. Fields that were guessed carry
  /// [MetadataSource.filename]; fields a human set carry
  /// [MetadataSource.manual].
  final TrackMetadata track;

  /// 0.0–1.0. Below [reviewThreshold] the track is surfaced for a human.
  final double confidence;

  /// Why this needs review, in words a human can act on.
  final String? reviewReason;

  /// Below this, we do not silently guess. Surfaced in the review sheet.
  static const double reviewThreshold = 0.55;

  bool get needsReview => confidence < reviewThreshold;

  @override
  String toString() =>
      'MatchResult(confidence: ${confidence.toStringAsFixed(2)}, '
      'reviewReason: $reviewReason)';
}