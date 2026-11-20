/// YouTube metadata by link.
///
/// The app does not download YouTube videos — YouTube's terms do not allow
/// that, and there is no legitimate download API. What it can do is read the
/// *metadata* of a link: the title, the channel, and the thumbnail. That is
/// enough to give a track a name, an artist and a poster, and to look its
/// lyrics up online.
///
/// The endpoint used here is oEmbed, which needs no key and no account.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;

/// What a YouTube link is pointing at.
class YouTubeMetadata {
  const YouTubeMetadata({
    required this.videoId,
    required this.title,
    required this.author,
    required this.thumbnailUrl,
  });

  final String videoId;
  final String title;
  final String author;
  final String thumbnailUrl;

  /// The watch URL for this video.
  String get url => 'https://www.youtube.com/watch?v=$videoId';
}

/// Reads the metadata of a YouTube link.
class YouTubeMetadataClient {
  YouTubeMetadataClient({
    http.Client? client,
    this.timeout = const Duration(seconds: 8),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final Duration timeout;

  static const String oembedUrl = 'https://www.youtube.com/oembed';

  /// Reads the metadata of [url], or returns null when it is not a YouTube
  /// link or the lookup fails.
  Future<YouTubeMetadata?> lookup(String url) async {
    final videoId = youtubeVideoId(url);
    if (videoId == null) return null;

    try {
      final response = await _client
          .get(
            Uri.parse(oembedUrl).replace(
              queryParameters: {'url': url, 'format': 'json'},
            ),
          )
          .timeout(timeout);
      if (response.statusCode != 200) return null;

      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return null;

      final title = decoded['title'];
      final author = decoded['author_name'];
      final thumbnail = decoded['thumbnail_url'];
      if (title is! String || title.isEmpty) return null;

      return YouTubeMetadata(
        videoId: videoId,
        title: title,
        author: author is String ? author : '',
        thumbnailUrl: thumbnail is String ? thumbnail : '',
      );
    } catch (_) {
      return null;
    }
  }
}

/// The video id of a YouTube link, or null when it is not one.
///
/// Handles the shapes people actually paste: `watch?v=`, `youtu.be/`,
/// `/shorts/`, `/embed/` and a bare id.
String? youtubeVideoId(String url) {
  final trimmed = url.trim();
  if (trimmed.isEmpty) return null;

  final uri = Uri.tryParse(trimmed);
  if (uri == null) return null;

  final host = uri.host.toLowerCase().replaceFirst('www.', '');

  if (host == 'youtu.be') {
    final segment = uri.pathSegments.firstOrNull;
    return _validId(segment);
  }
  if (host.endsWith('youtube.com')) {
    final videoId = uri.queryParameters['v'];
    if (videoId != null && videoId.isNotEmpty) return _validId(videoId);
    final segments = uri.pathSegments;
    if (segments.length >= 2 &&
        (segments.first == 'shorts' || segments.first == 'embed')) {
      return _validId(segments[1]);
    }
  }
  if (host.endsWith('youtube-nocookie.com')) {
    final segments = uri.pathSegments;
    if (segments.length >= 2 && segments.first == 'embed') {
      return _validId(segments[1]);
    }
  }
  return _validId(trimmed);
}

String? _validId(String? candidate) {
  if (candidate == null) return null;
  final value = candidate.trim();
  if (value.length != 11) return null;
  return RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(value) ? value : null;
}
