/// Lyrics lookup by name — LRCLIB first, lyrics.ovh as the fallback.
///
/// LRCLIB is the good one: it returns timed lyrics, which is what makes a
/// line light up as the song reaches it. It also takes the track duration,
/// which is how it avoids handing back the wrong song.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;

/// Where a set of lyrics came from.
enum LyricsSource {
  /// LRCLIB, with timings.
  lrclib,

  /// LRCLIB, without timings.
  lrclibPlain,

  /// lyrics.ovh — plain text only.
  lyricsOvh,
}

/// One lyrics hit.
class LyricsResult {
  const LyricsResult({
    required this.text,
    required this.synced,
    required this.source,
  });

  /// The raw lyrics. Timed lyrics are in LRC format.
  final String text;

  /// True when [text] carries timestamps.
  final bool synced;

  final LyricsSource source;

  String get sourceName => switch (source) {
    LyricsSource.lrclib => 'lrclib',
    LyricsSource.lrclibPlain => 'lrclib',
    LyricsSource.lyricsOvh => 'lyrics_ovh',
  };
}

/// Finds lyrics for a track by artist and title.
class LyricsClient {
  LyricsClient({http.Client? client, this.timeout = const Duration(seconds: 8)})
    : _client = client ?? http.Client();

  final http.Client _client;
  final Duration timeout;

  static const String lrclibUrl = 'https://lrclib.net/api/get';
  static const String lyricsOvhUrl = 'https://api.lyrics.ovh/v1';

  /// Looks up lyrics for [artist] and [title].
  ///
  /// [duration] is passed on when known — it is what makes the match
  /// trustworthy.
  Future<LyricsResult?> lookup({
    required String artist,
    required String title,
    String? album,
    Duration? duration,
  }) async {
    final result = await _lookupLrclib(
      artist: artist,
      title: title,
      album: album,
      duration: duration,
    );
    if (result != null) return result;
    return _lookupLyricsOvh(artist: artist, title: title);
  }

  Future<LyricsResult?> _lookupLrclib({
    required String artist,
    required String title,
    String? album,
    Duration? duration,
  }) async {
    final query = <String, String>{
      'artist_name': artist,
      'track_name': title,
    };
    if (album != null && album.trim().isNotEmpty) {
      query['album_name'] = album.trim();
    }
    if (duration != null) {
      query['duration'] = duration.inSeconds.toString();
    }

    try {
      final response = await _client
          .get(Uri.parse(lrclibUrl).replace(queryParameters: query))
          .timeout(timeout);
      if (response.statusCode != 200) return null;

      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return null;

      final synced = decoded['syncedLyrics'];
      if (synced is String && synced.trim().isNotEmpty) {
        return LyricsResult(
          text: synced,
          synced: true,
          source: LyricsSource.lrclib,
        );
      }
      final plain = decoded['plainLyrics'];
      if (plain is String && plain.trim().isNotEmpty) {
        return LyricsResult(
          text: plain,
          synced: false,
          source: LyricsSource.lrclibPlain,
        );
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<LyricsResult?> _lookupLyricsOvh({
    required String artist,
    required String title,
  }) async {
    try {
      final uri = Uri.parse('$lyricsOvhUrl/$artist/$title');
      final response = await _client.get(uri).timeout(timeout);
      if (response.statusCode != 200) return null;
      final text = response.body.trim();
      if (text.isEmpty) return null;
      return LyricsResult(
        text: text,
        synced: false,
        source: LyricsSource.lyricsOvh,
      );
    } catch (_) {
      return null;
    }
  }
}
