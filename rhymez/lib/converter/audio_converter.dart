/// Turning video into music.
///
/// A music video is a big file with a song inside it. Rhymez pulls the song
/// out and writes it as an MP3, which is a fraction of the size and plays
/// everywhere. 192 kbps is the sweet spot: transparent to the ear, and about
/// a third of the size of the original audio.
library;

import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_audio/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_audio/return_code.dart';
import 'package:path/path.dart' as p;

/// The result of one conversion.
class ConversionResult {
  const ConversionResult({required this.outputPath, required this.ok});

  final String outputPath;
  final bool ok;
}

/// Converts audio and video files to MP3 with ffmpeg.
class AudioConverter {
  /// Converts [inputPath] to an MP3 at [outputPath].
  ///
  /// The tags are written from the arguments given, not copied from the
  /// source, because a music video rarely has good tags. When [artworkPath]
  /// points at an image, it is embedded in the file so the player has a poster
  /// without needing the sidecar.
  Future<ConversionResult> toMp3(
    String inputPath, {
    required String outputPath,
    int bitrateKbps = 192,
    String? title,
    String? artist,
    String? album,
    int? trackNumber,
    String? artworkPath,
  }) async {
    final arguments = <String>[
      '-y',
      '-i',
      inputPath,
    ];

    final hasArtwork =
        artworkPath != null && File(artworkPath).existsSync();
    if (hasArtwork) {
      arguments.addAll(['-i', artworkPath]);
    }

    arguments.addAll([
      '-vn',
      '-map_metadata',
      '-1',
      '-acodec',
      'libmp3lame',
      '-b:a',
      '${bitrateKbps}k',
      '-ar',
      '44100',
      '-ac',
      '2',
    ]);

    if (hasArtwork) {
      arguments.addAll([
        '-map',
        '1:v',
        '-c:v',
        'copy',
        '-id3v2_version',
        '3',
        '-disposition:v',
        'attached_pic',
      ]);
    }

    if (title != null && title.isNotEmpty) {
      arguments.addAll(['-metadata', 'title=$title']);
    }
    if (artist != null && artist.isNotEmpty) {
      arguments.addAll(['-metadata', 'artist=$artist']);
    }
    if (album != null && album.isNotEmpty) {
      arguments.addAll(['-metadata', 'album=$album']);
    }
    if (trackNumber != null) {
      arguments.addAll(['-metadata', 'track=${trackNumber + 1}']);
    }

    arguments.add(outputPath);

    try {
      final session = await FFmpegKit.executeWithArguments(arguments);
      final returnCode = await session.getReturnCode();
      final ok =
          ReturnCode.isSuccess(returnCode) && File(outputPath).existsSync();
      return ConversionResult(outputPath: outputPath, ok: ok);
    } catch (_) {
      return ConversionResult(outputPath: outputPath, ok: false);
    }
  }

  /// Cuts a piece out of a file and writes it as an MP3.
  ///
  /// [start] and [end] are moments in the file. The cut keeps the tags of
  /// the original, and the cover when one is given.
  Future<ConversionResult> trim(
    String inputPath, {
    required String outputPath,
    required Duration start,
    required Duration end,
    int bitrateKbps = 192,
    String? title,
    String? artist,
    String? album,
    int? trackNumber,
    String? artworkPath,
  }) async {
    final length = end - start;
    if (length <= Duration.zero) {
      return ConversionResult(outputPath: outputPath, ok: false);
    }

    final arguments = <String>[
      '-y',
      '-ss',
      _timestamp(start),
      '-i',
      inputPath,
    ];

    final hasArtwork = artworkPath != null && File(artworkPath).existsSync();
    if (hasArtwork) {
      arguments.addAll(['-i', artworkPath]);
    }

    arguments.addAll([
      '-t',
      _timestamp(length),
      '-vn',
      '-map_metadata',
      '-1',
      '-acodec',
      'libmp3lame',
      '-b:a',
      '${bitrateKbps}k',
      '-ar',
      '44100',
      '-ac',
      '2',
    ]);

    if (hasArtwork) {
      arguments.addAll([
        '-map',
        '1:v',
        '-c:v',
        'copy',
        '-id3v2_version',
        '3',
        '-disposition:v',
        'attached_pic',
      ]);
    }

    if (title != null && title.isNotEmpty) {
      arguments.addAll(['-metadata', 'title=$title']);
    }
    if (artist != null && artist.isNotEmpty) {
      arguments.addAll(['-metadata', 'artist=$artist']);
    }
    if (album != null && album.isNotEmpty) {
      arguments.addAll(['-metadata', 'album=$album']);
    }
    if (trackNumber != null) {
      arguments.addAll(['-metadata', 'track=${trackNumber + 1}']);
    }

    arguments.add(outputPath);

    try {
      final session = await FFmpegKit.executeWithArguments(arguments);
      final returnCode = await session.getReturnCode();
      final ok =
          ReturnCode.isSuccess(returnCode) && File(outputPath).existsSync();
      return ConversionResult(outputPath: outputPath, ok: ok);
    } catch (_) {
      return ConversionResult(outputPath: outputPath, ok: false);
    }
  }

  /// The MP3 path for a source file, next to it.
  static String mp3PathFor(String sourcePath) =>
      p.join(p.dirname(sourcePath), '${p.basenameWithoutExtension(sourcePath)}.mp3');

  /// The path of a trimmed copy, next to the original.
  static String trimmedPathFor(String sourcePath) {
    final directory = p.dirname(sourcePath);
    final stem = p.basenameWithoutExtension(sourcePath);
    var candidate = p.join(directory, '$stem (trimmed).mp3');
    var counter = 2;
    while (File(candidate).existsSync()) {
      candidate = p.join(directory, '$stem (trimmed $counter).mp3');
      counter++;
    }
    return candidate;
  }

  /// A moment as ffmpeg wants it.
  static String _timestamp(Duration duration) {
    final seconds = duration.inMilliseconds / 1000;
    return seconds.toStringAsFixed(3);
  }
}
