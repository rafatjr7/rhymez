/// Artwork lookup by name — iTunes Search API.
///
/// No key, no account, and the results carry the album art. This is the step
/// that gives a track a poster when the file itself has none.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'filename_parser.dart';

enum ArtworkSearchFailure { connection, rateLimited, service, invalidResponse }

class ArtworkSearchOutcome {
  const ArtworkSearchOutcome({this.results = const [], this.failure});

  final List<ArtworkResult> results;
  final ArtworkSearchFailure? failure;
}

/// One artwork hit.
class ArtworkResult {
  const ArtworkResult({
    required this.artworkUrl,
    this.trackName,
    this.artistName,
    this.albumName,
  });

  /// The 600×600 image URL.
  final String artworkUrl;

  final String? trackName;
  final String? artistName;
  final String? albumName;
}

/// Finds artwork for a track by artist and title.
class ArtworkClient {
  ArtworkClient({
    http.Client? client,
    this.timeout = const Duration(seconds: 15),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final Duration timeout;
  DateTime? _retryAfter;
  final _cache = <Uri, ({DateTime expires, ArtworkSearchOutcome outcome})>{};

  static const String searchUrl = 'https://itunes.apple.com/search';

  /// Looks up artwork for [artist] and [title].
  ///
  /// Returns null when nothing matches, when the network fails, or when the
  /// service is rate limiting us. Artwork is never worth failing an import
  /// over.
  Future<ArtworkResult?> lookup({
    required String artist,
    required String title,
    String? album,
  }) async {
    final results = await lookupAll(artist: artist, title: title, album: album);
    return results.isEmpty ? null : results.first;
  }

  /// Looks up artwork for [artist] and [title], returning every hit.
  ///
  /// A search for `Artist Song` often returns a live version first and the
  /// studio cut second, so the caller may want to look at all of them and
  /// pick the one that really matches.
  Future<List<ArtworkResult>> lookupAll({
    required String artist,
    required String title,
    String? album,
  }) async {
    final term = [
      artist,
      title,
    ].where((part) => part.trim().isNotEmpty).join(' ').trim();
    if (term.isEmpty) return const [];

    return (await _searchTerm(term)).results;
  }

  /// Manual cover search: retry a genuine empty match with simpler metadata.
  /// Stop on service errors so rate limits do not trigger more requests.
  Future<ArtworkSearchOutcome> search({
    required String artist,
    required String title,
    String? album,
    String country = 'US',
  }) async {
    String join(String a, String b) =>
        [a.trim(), b.trim()].where((s) => s.isNotEmpty).join(' ');
    final cleanTitle = stripNoiseTags(
      title.replaceFirst(
        RegExp(r'\.(mp3|m4a|flac|ogg|wav|aac|opus)$', caseSensitive: false),
        '',
      ),
    );
    final primaryArtist = splitFeaturedArtists(artist).primary;
    final terms = <String>{
      join(artist, title),
      join(primaryArtist, cleanTitle),
      if (cleanTitle.isNotEmpty) cleanTitle,
      if (title.trim().isEmpty && album != null) join(primaryArtist, album),
    }..remove('');
    for (final term in terms) {
      final outcome = await _searchTerm(term, country: country);
      if (outcome.failure != null || outcome.results.isNotEmpty) return outcome;
    }
    return const ArtworkSearchOutcome();
  }

  Future<ArtworkSearchOutcome> _searchTerm(
    String term, {
    String country = 'US',
  }) async {
    final uri = Uri.parse(searchUrl).replace(
      queryParameters: {
        'term': term,
        'media': 'music',
        'entity': 'song',
        'country': country,
        'limit': '25',
      },
    );

    final now = DateTime.now();
    final cached = _cache[uri];
    if (cached != null && cached.expires.isAfter(now)) return cached.outcome;
    if (_retryAfter?.isAfter(now) ?? false) {
      return const ArtworkSearchOutcome(
        failure: ArtworkSearchFailure.rateLimited,
      );
    }
    try {
      final response = await _client.get(uri).timeout(timeout);
      if (response.statusCode == 429) {
        final seconds =
            int.tryParse(response.headers['retry-after'] ?? '') ?? 60;
        _retryAfter = DateTime.now().add(
          Duration(seconds: seconds < 60 ? 60 : seconds),
        );
        return const ArtworkSearchOutcome(
          failure: ArtworkSearchFailure.rateLimited,
        );
      }
      if (response.statusCode != 200) {
        return const ArtworkSearchOutcome(
          failure: ArtworkSearchFailure.service,
        );
      }
      try {
        final outcome = ArtworkSearchOutcome(
          results: _parse(utf8.decode(response.bodyBytes)),
        );
        if (outcome.results.isNotEmpty) {
          if (_cache.length >= 50) _cache.remove(_cache.keys.first);
          _cache[uri] = (
            expires: now.add(const Duration(minutes: 10)),
            outcome: outcome,
          );
        }
        return outcome;
      } catch (_) {
        return const ArtworkSearchOutcome(
          failure: ArtworkSearchFailure.invalidResponse,
        );
      }
    } catch (_) {
      return const ArtworkSearchOutcome(
        failure: ArtworkSearchFailure.connection,
      );
    }
  }

  List<ArtworkResult> _parse(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! Map) throw const FormatException('Expected search object');
    final results = decoded['results'];
    if (results is! List) throw const FormatException('Expected results list');

    final parsed = <ArtworkResult>[];
    for (final result in results) {
      if (result is! Map) continue;
      final raw = result['artworkUrl100'];
      if (raw is! String || raw.isEmpty) continue;
      parsed.add(
        ArtworkResult(
          artworkUrl: upscale(raw),
          trackName: result['trackName'] is String
              ? result['trackName'] as String
              : null,
          artistName: result['artistName'] is String
              ? result['artistName'] as String
              : null,
          albumName: result['collectionName'] is String
              ? result['collectionName'] as String
              : null,
        ),
      );
    }
    return parsed;
  }

  /// The API only returns 100×100 images; the URL pattern makes a bigger one
  /// free.
  static String upscale(String artworkUrl) =>
      artworkUrl.replaceAll('100x100', '600x600');

  /// Downloads an image, so the app can keep it and never ask again.
  Future<Uint8List?> download(String artworkUrl) async {
    try {
      final response = await _client
          .get(Uri.parse(artworkUrl))
          .timeout(timeout);
      if (response.statusCode != 200) return null;
      if (response.bodyBytes.isEmpty) return null;
      return response.bodyBytes;
    } catch (_) {
      return null;
    }
  }
}
