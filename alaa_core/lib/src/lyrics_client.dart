/// Lyrics lookup: LRCLIB first, lyrics.ovh as a plain-text fallback.
library;

import 'dart:convert';
import 'package:http/http.dart' as http;

enum LyricsSource { lrclib, lrclibPlain, lyricsOvh }

class LyricsResult {
  const LyricsResult({
    required this.text,
    required this.synced,
    required this.source,
  });
  final String text;
  final bool synced;
  final LyricsSource source;
  String get sourceName => switch (source) {
    LyricsSource.lrclib || LyricsSource.lrclibPlain => 'lrclib',
    LyricsSource.lyricsOvh => 'lyrics_ovh',
  };
}

/// Separates a real no-match from a timeout, rate limit or invalid response.
/// A provider can fail temporarily even if the fallback supplies usable lyrics.
class LyricsLookupOutcome {
  const LyricsLookupOutcome({
    this.lyrics,
    this.temporaryFailure = false,
    this.instrumental = false,
    this.retryAfter = const [],
  });
  final LyricsResult? lyrics;
  final bool temporaryFailure;
  final bool instrumental;

  /// Raw Retry-After headers, interpreted by the platform's retry scheduler.
  final List<String> retryAfter;
}

class LyricsClient {
  LyricsClient({http.Client? client, this.timeout = const Duration(seconds: 8)})
    : _client = client ?? http.Client();
  final http.Client _client;
  final Duration timeout;
  static const String lrclibUrl = 'https://lrclib.net/api/get';
  static const String lyricsOvhUrl = 'https://api.lyrics.ovh/v1';

  /// Convenience API retained for callers that only need the lyrics.
  Future<LyricsResult?> lookup({
    required String artist,
    required String title,
    String? album,
    Duration? duration,
  }) async => (await lookupWithStatus(
    artist: artist,
    title: title,
    album: album,
    duration: duration,
  )).lyrics;

  Future<LyricsLookupOutcome> lookupWithStatus({
    required String artist,
    required String title,
    String? album,
    Duration? duration,
  }) async {
    final primary = await _lookupLrclib(
      artist: artist,
      title: title,
      album: album,
      duration: duration,
    );
    if (primary.lyrics != null || primary.instrumental) return primary;
    final fallback = await _lookupLyricsOvh(artist: artist, title: title);
    return LyricsLookupOutcome(
      lyrics: fallback.lyrics,
      temporaryFailure: primary.temporaryFailure || fallback.temporaryFailure,
      retryAfter: [...primary.retryAfter, ...fallback.retryAfter],
    );
  }

  LyricsLookupOutcome _httpFailure(http.Response response) {
    final status = response.statusCode;
    final retryAfter = response.headers['retry-after'];
    return LyricsLookupOutcome(
      temporaryFailure:
          status == 408 || status == 425 || status == 429 || status >= 500,
      retryAfter: retryAfter == null ? const [] : [retryAfter],
    );
  }

  Future<LyricsLookupOutcome> _lookupLrclib({
    required String artist,
    required String title,
    String? album,
    Duration? duration,
  }) async {
    final query = <String, String>{'artist_name': artist, 'track_name': title};
    if (album != null && album.trim().isNotEmpty) {
      query['album_name'] = album.trim();
    }
    if (duration != null) query['duration'] = duration.inSeconds.toString();
    try {
      final response = await _client
          .get(Uri.parse(lrclibUrl).replace(queryParameters: query))
          .timeout(timeout);
      if (response.statusCode != 200) return _httpFailure(response);
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map) {
        return const LyricsLookupOutcome(temporaryFailure: true);
      }
      if (decoded['instrumental'] == true) {
        return const LyricsLookupOutcome(instrumental: true);
      }
      final synced = decoded['syncedLyrics'];
      if (synced is String && synced.trim().isNotEmpty) {
        return LyricsLookupOutcome(
          lyrics: LyricsResult(
            text: synced,
            synced: true,
            source: LyricsSource.lrclib,
          ),
        );
      }
      final plain = decoded['plainLyrics'];
      if (plain is String && plain.trim().isNotEmpty) {
        return LyricsLookupOutcome(
          lyrics: LyricsResult(
            text: plain,
            synced: false,
            source: LyricsSource.lrclibPlain,
          ),
        );
      }
      if (!decoded.containsKey('syncedLyrics') &&
          !decoded.containsKey('plainLyrics')) {
        return const LyricsLookupOutcome(temporaryFailure: true);
      }
      return const LyricsLookupOutcome();
    } catch (_) {
      return const LyricsLookupOutcome(temporaryFailure: true);
    }
  }

  Future<LyricsLookupOutcome> _lookupLyricsOvh({
    required String artist,
    required String title,
  }) async {
    try {
      // Encode each segment separately: artist/title may themselves contain /?#.
      final uri = Uri.parse(
        lyricsOvhUrl,
      ).replace(pathSegments: ['v1', artist, title]);
      final response = await _client.get(uri).timeout(timeout);
      if (response.statusCode != 200) return _httpFailure(response);
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map || decoded['lyrics'] is! String) {
        return const LyricsLookupOutcome(temporaryFailure: true);
      }
      final text = (decoded['lyrics'] as String).trim();
      if (text.isEmpty) return const LyricsLookupOutcome();
      return LyricsLookupOutcome(
        lyrics: LyricsResult(
          text: text,
          synced: false,
          source: LyricsSource.lyricsOvh,
        ),
      );
    } catch (_) {
      return const LyricsLookupOutcome(temporaryFailure: true);
    }
  }
}
