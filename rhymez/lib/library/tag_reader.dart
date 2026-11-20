/// Reads tags off a file and merges them with what the filename says.
library;

import 'package:alaa_core/alaa_core.dart';
import 'package:audiotags/audiotags.dart';

/// What reading one file produced.
class TrackReadResult {
  const TrackReadResult({
    required this.metadata,
    required this.confidence,
    this.reviewReason,
  });

  final TrackMetadata metadata;

  /// 0.0–1.0. Compared against [MatchResult.reviewThreshold].
  final double confidence;

  /// Why this needs a human, in words worth acting on.
  final String? reviewReason;
}

/// Turns a file on disk into metadata.
///
/// Tags win; the filename fills the gaps. If neither can name the track, the
/// result is marked for review rather than being given a made-up name.
class TagReader {
  Future<TrackReadResult> read(
    String path, {
    required String fileName,
  }) async {
    final guess = parseFilename(fileName);
    TrackMetadata? tagged;

    try {
      final tag = await AudioTags.read(path);
      if (tag != null) tagged = _fromTag(tag);
    } catch (_) {
      tagged = null;
    }

    final title = _firstNonEmpty(tagged?.title, guess.title);
    final artist = _firstNonEmpty(tagged?.artist, guess.artist);
    final album = _firstNonEmpty(tagged?.album, null);

    final hasTaggedIdentity =
        tagged?.title != null && tagged?.artist != null;
    final source = hasTaggedIdentity
        ? MetadataSource.embeddedTag
        : MetadataSource.filename;

    final metadata = TrackMetadata(
      title: title,
      artist: artist,
      album: album,
      albumArtist: tagged?.albumArtist,
      genre: tagged?.genre,
      year: tagged?.year,
      trackNumber: tagged?.trackNumber ?? guess.trackNumber,
      trackTotal: tagged?.trackTotal,
      discNumber: tagged?.discNumber,
      duration: tagged?.duration,
      embeddedArtwork: tagged?.embeddedArtwork,
      source: source,
    );

    var confidence = 0.0;
    String? reviewReason;
    if (hasTaggedIdentity) {
      confidence = 1.0;
    } else if (artist != null && title != null) {
      confidence = guess.confidence;
    } else if (title != null) {
      confidence = guess.confidence;
      reviewReason = 'No artist found for this track';
    } else {
      confidence = 0;
      reviewReason = 'No title found for this track';
    }

    return TrackReadResult(
      metadata: metadata,
      confidence: confidence.clamp(0.0, 1.0),
      reviewReason: reviewReason,
    );
  }

  TrackMetadata _fromTag(Tag tag) => TrackMetadata(
    title: _clean(tag.title),
    artist: _clean(tag.trackArtist),
    album: _clean(tag.album),
    albumArtist: _clean(tag.albumArtist),
    genre: _clean(tag.genre),
    year: tag.year,
    trackNumber: tag.trackNumber,
    trackTotal: tag.trackTotal,
    discNumber: tag.discNumber,
    duration: tag.duration == null
        ? null
        : Duration(seconds: tag.duration!),
    embeddedArtwork: tag.pictures.isEmpty ? null : tag.pictures.first.bytes,
    source: MetadataSource.embeddedTag,
  );

  String? _clean(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  String? _firstNonEmpty(String? first, String? second) {
    final a = _clean(first);
    if (a != null) return a;
    return _clean(second);
  }
}
