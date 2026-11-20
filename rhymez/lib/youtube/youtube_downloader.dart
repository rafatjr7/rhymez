/// Downloading a song from a YouTube link.
///
/// The flow is: read the link, ask YouTube for the audio-only stream, pull
/// that stream down, turn it into an MP3, then let the ordinary import
/// pipeline do the rest — name, artist, poster and lyrics are all worked out
/// from the video's title and channel.
///
/// The poster is the original album cover, found by name through iTunes. The
/// YouTube thumbnail is only used when the song cannot be identified, because
/// a thumbnail is a picture of the video, not the record.
///
/// Use this for music you have the right to keep offline.
library;

import 'dart:io';

import 'package:alaa_core/alaa_core.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../converter/audio_converter.dart';

/// What a download produced.
class YouTubeDownload {
  const YouTubeDownload({
    required this.path,
    required this.title,
    required this.artist,
    required this.videoId,
    this.album,
    this.hasOriginalPoster = false,
  });

  final String path;
  final String title;
  final String artist;
  final String videoId;
  final String? album;

  /// True when the poster is the real album cover rather than the thumbnail.
  final bool hasOriginalPoster;
}

/// Raised when a link cannot be turned into a song.
class YouTubeDownloadException implements Exception {
  const YouTubeDownloadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Downloads the audio of a YouTube link as an MP3.
class YouTubeDownloader {
  YouTubeDownloader({
    YoutubeExplode? youtube,
    YouTubeMetadataClient? metadataClient,
    AudioConverter? converter,
    ArtworkClient? artworkClient,
    http.Client? client,
  }) : _youtube = youtube ?? YoutubeExplode(),
       _metadataClient = metadataClient ?? YouTubeMetadataClient(),
       _converter = converter ?? AudioConverter(),
       _artworkClient = artworkClient ?? ArtworkClient(),
       _client = client ?? http.Client();

  final YoutubeExplode _youtube;
  final YouTubeMetadataClient _metadataClient;
  final AudioConverter _converter;
  final ArtworkClient _artworkClient;
  final http.Client _client;

  /// Downloads the song at [url] into [targetDirectory].
  ///
  /// Throws [YouTubeDownloadException] when the link is not a YouTube video or
  /// the download fails.
  Future<YouTubeDownload> download(
    String url, {
    required Directory targetDirectory,
  }) async {
    final videoId = youtubeVideoId(url);
    if (videoId == null) {
      throw const YouTubeDownloadException(
        'That does not look like a YouTube link',
      );
    }

    final Uri streamUrl;
    try {
      final manifest = await _youtube.videos.streams.getManifest(
        VideoId(videoId),
      );
      final streams = manifest.audioOnly.isNotEmpty
          ? manifest.audioOnly
          : manifest.audio;
      if (streams.isEmpty) {
        throw const YouTubeDownloadException('This video has no audio track');
      }
      final best = streams.reduce(
        (a, b) => b.bitrate.bitsPerSecond > a.bitrate.bitsPerSecond ? b : a,
      );
      streamUrl = best.url;
    } on YouTubeDownloadException {
      rethrow;
    } catch (_) {
      throw const YouTubeDownloadException(
        'YouTube did not hand over this video',
      );
    }

    if (!targetDirectory.existsSync()) {
      await targetDirectory.create(recursive: true);
    }

    final temporary = File(p.join(targetDirectory.path, '$videoId.source'));
    try {
      await _downloadTo(streamUrl, temporary);
    } catch (_) {
      throw const YouTubeDownloadException('The download failed');
    }

    final metadata = await _metadataClient.lookup(url);
    final title = metadata?.title ?? videoId;
    final guess = parseFilename('$title.mp3');
    final songTitle = guess.title ?? title;
    final artist = guess.artist ?? normalizeArtist(metadata?.author ?? '') ?? '';

    final poster = await _findPoster(
      artist: artist,
      title: songTitle,
      thumbnailUrl: metadata?.thumbnailUrl,
      directory: targetDirectory,
      videoId: videoId,
    );

    final safeTitle = _safeFileName(
      artist.isEmpty ? songTitle : '$artist - $songTitle',
    );
    final outputPath = p.join(targetDirectory.path, '$safeTitle.mp3');

    final conversion = await _converter.toMp3(
      temporary.path,
      outputPath: outputPath,
      title: songTitle,
      artist: artist,
      album: poster.albumName,
      artworkPath: poster.path,
    );

    if (temporary.existsSync()) {
      try {
        await temporary.delete();
      } catch (_) {
        // The leftover is harmless.
      }
    }
    if (poster.path != null) {
      try {
        await File(poster.path!).delete();
      } catch (_) {
        // The leftover is harmless.
      }
    }

    if (!conversion.ok) {
      throw const YouTubeDownloadException('The audio could not be converted');
    }

    return YouTubeDownload(
      path: outputPath,
      title: songTitle,
      artist: artist,
      videoId: videoId,
      album: poster.albumName,
      hasOriginalPoster: poster.isOriginal,
    );
  }

  /// Finds the poster for the song.
  ///
  /// The album cover is the one that belongs with the recording, so it is
  /// looked up by name first. The video's own thumbnail is the fallback for
  /// when the song cannot be identified — better a picture of the video than
  /// nothing at all.
  Future<_Poster> _findPoster({
    required String artist,
    required String title,
    required String? thumbnailUrl,
    required Directory directory,
    required String videoId,
  }) async {
    final original = await _originalPoster(artist: artist, title: title);
    if (original != null) {
      return original;
    }

    if (thumbnailUrl != null && thumbnailUrl.isNotEmpty) {
      try {
        final response = await _client.get(Uri.parse(thumbnailUrl));
        if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
          final file = File(p.join(directory.path, '$videoId.jpg'));
          await file.writeAsBytes(response.bodyBytes, flush: true);
          return _Poster(path: file.path, isOriginal: false);
        }
      } catch (_) {
        // No thumbnail, no problem.
      }
    }

    return const _Poster(path: null, isOriginal: false);
  }

  /// Looks up the original album cover by name and checks that the hit really
  /// is the same song.
  Future<_Poster?> _originalPoster({
    required String artist,
    required String title,
  }) async {
    if (artist.trim().isEmpty || title.trim().isEmpty) return null;

    final hits = await _artworkClient.lookupAll(artist: artist, title: title);
    for (final hit in hits) {
      if (!songMatches(
        artist: artist,
        title: title,
        hitArtist: hit.artistName,
        hitTitle: hit.trackName,
      )) {
        continue;
      }
      final bytes = await _artworkClient.download(hit.artworkUrl);
      if (bytes == null || bytes.isEmpty) continue;
      final file = File(
        p.join(
          Directory.systemTemp.path,
          'poster-${DateTime.now().microsecondsSinceEpoch}.jpg',
        ),
      );
      await file.writeAsBytes(bytes, flush: true);
      return _Poster(path: file.path, isOriginal: true, albumName: hit.albumName);
    }
    return null;
  }

  /// Whether an iTunes hit is the same recording as the video.
  ///
  /// Both the artist and the title have to line up. A title alone is not
  /// enough: "Sonnet" is not "Song", and a remix is not the original.
  Future<void> _downloadTo(Uri url, File target) async {
    final request = http.Request('GET', url);
    final response = await _client.send(request);
    if (response.statusCode != 200) {
      throw const YouTubeDownloadException('The download failed');
    }
    final sink = target.openWrite();
    await response.stream.pipe(sink);
    await sink.flush();
    await sink.close();
  }

  static String _safeFileName(String value) {
    final cleaned = value.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-').trim();
    return cleaned.isEmpty ? 'track' : cleaned;
  }
}

/// The poster chosen for a download, and where it sits on disk.
class _Poster {
  const _Poster({required this.path, required this.isOriginal, this.albumName});

  final String? path;
  final bool isOriginal;
  final String? albumName;
}
