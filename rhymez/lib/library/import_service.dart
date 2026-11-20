/// Getting music into the app, and into the index.
///
/// Two routes, one pipeline:
///
///   * the Files picker — the user picks files, the app copies them into its
///     own storage so it owns them forever;
///   * `On My iPhone / Rhymez` in Explorer — the user drops files into the
///     app's documents folder and the scanner notices them.
///
/// The pipeline is the same for both: read the tags, fall back to the filename,
/// find the sidecars that belong to the track, and write one index row.
library;

import 'dart:convert';
import 'dart:io';

import 'package:alaa_core/alaa_core.dart';
import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as p;

import '../converter/audio_converter.dart';
import 'library_models.dart';
import 'library_repository.dart';
import 'tag_reader.dart';

/// Imports files into the library.
class ImportService {
  ImportService({
    required this.repository,
    required this.tagReader,
    required this.documentsDirectory,
    ArtworkClient? artworkClient,
    LyricsClient? lyricsClient,
    AudioConverter? converter,
  }) : artworkClient = artworkClient ?? ArtworkClient(),
       lyricsClient = lyricsClient ?? LyricsClient(),
       converter = converter ?? AudioConverter();

  final LibraryRepository repository;
  final TagReader tagReader;
  final Directory documentsDirectory;
  final ArtworkClient artworkClient;
  final LyricsClient lyricsClient;
  final AudioConverter converter;

  static const Set<String> audioExtensions = {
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
    'aiff',
    'aif',
  };

  static const Set<String> artworkExtensions = {'jpg', 'jpeg', 'png', 'webp'};

  static const Set<String> lyricsExtensions = {'lrc', 'txt'};

  /// Files that carry a video. These are turned into MP3s on the way in.
  static const Set<String> videoExtensions = {
    'mp4',
    'm4v',
    'mov',
    'webm',
    'avi',
    'mkv',
    'flv',
  };

  final TransferStabilityTracker _stability = TransferStabilityTracker(
    requiredTicks: 2,
  );
  int _tick = 0;

  /// True when [name] looks like an audio file Rhymez can play.
  static bool isAudioFileName(String name) =>
      audioExtensions.contains(_extensionOf(name));

  /// Opens the picker, copies what the user chose into app storage, and
  /// indexes it. Returns how many tracks were added.
  Future<int> pickAndImport() async {
    const audioGroup = XTypeGroup(
      label: 'Audio',
      extensions: ['mp3', 'm4a', 'm4b', 'mp4', 'aac', 'flac', 'ogg', 'opus', 'wav'],
    );
    const lyricsGroup = XTypeGroup(label: 'Lyrics', extensions: ['lrc', 'txt']);
    const artworkGroup = XTypeGroup(
      label: 'Artwork',
      extensions: ['jpg', 'jpeg', 'png'],
    );

    final picked = await openFiles(
      acceptedTypeGroups: const [audioGroup, lyricsGroup, artworkGroup],
    );
    if (picked.isEmpty) return 0;

    var imported = 0;
    for (final file in picked) {
      final target = await _copyIntoDocuments(file);
      if (target == null) continue;
      if (!isAudioFileName(p.basename(target.path))) continue;
      final track = await importFile(target);
      if (track != null) imported++;
    }
    return imported;
  }

  /// Looks for files that appeared in the documents folder and imports the
  /// ones that have stopped growing.
  Future<int> scan() async {
    _tick++;
    final ready = <File>[];

    final List<File> files;
    try {
      files = documentsDirectory
          .listSync(recursive: true)
          .whereType<File>()
          .toList();
    } catch (_) {
      return 0;
    }

    for (final file in files) {
      final name = p.basename(file.path);
      if (name.startsWith('._')) continue;
      if (!isAudioFileName(name)) continue;
      final stat = file.statSync();
      if (_stability.observe(file.path, stat.size, tick: _tick)) {
        ready.add(file);
      }
    }

    var imported = 0;
    for (final file in ready) {
      final track = await importFile(file);
      if (track != null) imported++;
    }
    return imported;
  }

  /// Indexes one audio file, pairing it with the lyrics and poster that share
  /// its name.
  ///
  /// A video that is dropped in is turned into an MP3 first, and the video is
  /// then removed: the song is what matters, and it is a fraction of the size.
  Future<LibraryTrack?> importFile(File file) async {
    var relPath = p.relative(file.path, from: documentsDirectory.path);
    var stat = file.statSync();
    var mtime = stat.modified.millisecondsSinceEpoch / 1000;

    final existing = await repository.trackByRelPath(relPath);
    if (existing != null &&
        existing.sizeBytes == stat.size &&
        existing.mtime == mtime) {
      return existing;
    }

    var fileName = p.basename(file.path);
    var read = await tagReader.read(file.path, fileName: fileName);

    if (videoExtensions.contains(_extensionOf(fileName))) {
      final converted = await _convertVideo(file, read);
      if (converted != null) {
        file = converted;
        fileName = p.basename(file.path);
        relPath = p.relative(file.path, from: documentsDirectory.path);
        stat = file.statSync();
        mtime = stat.modified.millisecondsSinceEpoch / 1000;
        read = await tagReader.read(file.path, fileName: fileName);
      }
    }

    final siblings = <String>[];
    try {
      for (final sibling in file.parent.listSync().whereType<File>()) {
        siblings.add(p.basename(sibling.path));
      }
    } catch (_) {
      // A directory we cannot list simply has no sidecars.
    }

    final sidecars = findSidecars(
      siblingNames: siblings,
      audioName: fileName,
      album: read.metadata.album,
    );

    String? artworkPath;
    String? lyricsPath;
    String? lyrics;
    bool lyricsSynced = false;
    String? lyricsSource;

    final lyricsName = sidecars?.lyricsFileName;
    if (lyricsName != null) {
      final lyricFile = File(p.join(file.parent.path, lyricsName));
      try {
        final text = await lyricFile.readAsString();
        final document = parseLrc(text);
        lyrics = text;
        lyricsSynced = document.isSynced;
        lyricsPath = p.relative(lyricFile.path, from: documentsDirectory.path);
        lyricsSource = sidecars?.lyricsKind == SidecarKind.syncedLyrics
            ? 'sidecar_lrc'
            : 'sidecar_txt';
      } catch (_) {
        // An unreadable lyric file must not cost us the track.
      }
    }

    final artworkName = sidecars?.artworkFileName;
    if (artworkName != null) {
      artworkPath = p.relative(
        p.join(file.parent.path, artworkName),
        from: documentsDirectory.path,
      );
    } else if (read.metadata.embeddedArtwork != null) {
      artworkPath = await _cacheArtwork(read.metadata.embeddedArtwork!);
    }

    final artist = read.metadata.artist;
    final track = LibraryTrack(
      id: contentHash(utf8.encode(relPath)),
      relPath: relPath,
      fileName: fileName,
      ext: _extensionOf(fileName),
      sizeBytes: stat.size,
      mtime: mtime,
      durationMs: read.metadata.duration?.inMilliseconds,
      artist: artist,
      album: read.metadata.album,
      title: read.metadata.title,
      artistKey: artist == null ? null : artistGroupKey(artist),
      year: read.metadata.year,
      trackNo: read.metadata.trackNumber,
      genre: read.metadata.genre,
      artworkPath: artworkPath,
      lyricsSource: lyricsSource,
      lyricsSynced: lyricsSynced,
      lyricsPath: lyricsPath,
      lyrics: lyrics,
      matchConfidence: read.confidence,
      needsReview: read.confidence < MatchResult.reviewThreshold,
      addedAt: existing?.addedAt ?? DateTime.now().millisecondsSinceEpoch / 1000,
      lastPlayedAt: existing?.lastPlayedAt,
      playCount: existing?.playCount ?? 0,
    );

    await repository.upsert(track);
    return track;
  }

  /// Turns a music video into an MP3 and removes the video.
  ///
  /// Returns the MP3, or null when the conversion failed — in which case the
  /// video stays and is indexed as it is, because losing a file is worse than
  /// keeping a big one.
  Future<File?> _convertVideo(File video, TrackReadResult read) async {
    final outputPath = AudioConverter.mp3PathFor(video.path);
    String? artworkPath;
    final embedded = read.metadata.embeddedArtwork;
    if (embedded != null) {
      artworkPath = await _cacheArtwork(embedded);
    }

    final result = await converter.toMp3(
      video.path,
      outputPath: outputPath,
      title: read.metadata.title,
      artist: read.metadata.artist,
      album: read.metadata.album,
      trackNumber: read.metadata.trackNumber,
      artworkPath: artworkPath,
    );
    if (!result.ok) return null;

    try {
      await video.delete();
    } catch (_) {
      // If it cannot be deleted, it simply stays there.
    }
    return File(outputPath);
  }

  /// Fills in what the file itself did not carry: artwork from iTunes, lyrics
  /// from LRCLIB.
  ///
  /// Nothing here is allowed to fail an import — a track with no artwork is
  /// still a track. The attempt is remembered, so a song that has no artwork
  /// is not looked up again on every launch.
  Future<LibraryTrack?> enrich(LibraryTrack track) async {
    if (track.enrichmentTried) return track;
    if (!track.hasArtist && !track.hasTitle) {
      return _markTried(track);
    }

    var artworkPath = track.artworkPath;
    var lyrics = track.lyrics;
    var lyricsSynced = track.lyricsSynced;
    var lyricsSource = track.lyricsSource;
    var lyricsPath = track.lyricsPath;

    artworkPath ??= await _fetchArtwork(track);

    if (lyrics == null) {
      final result = await lyricsClient.lookup(
        artist: track.displayArtist,
        title: track.displayTitle,
        album: track.album,
        duration: track.duration,
      );
      if (result != null) {
        lyrics = result.text;
        lyricsSynced = result.synced;
        lyricsSource = result.sourceName;
        lyricsPath = await _writeLyricsBeside(track, result);
      }
    }

    final enriched = track.copyWith(
      artworkPath: artworkPath,
      lyrics: lyrics,
      lyricsSynced: lyricsSynced,
      lyricsSource: lyricsSource,
      lyricsPath: lyricsPath,
      enrichmentTried: true,
    );
    await repository.upsert(enriched);
    return enriched;
  }

  /// Enriches every track that is still missing artwork or lyrics.
  Future<int> enrichPending({int limit = 25}) async {
    final pending = await repository.pendingEnrichment(limit: limit);
    var enriched = 0;
    for (final track in pending) {
      final result = await enrich(track);
      if (result != null) enriched++;
    }
    return enriched;
  }

  Future<LibraryTrack> _markTried(LibraryTrack track) async {
    final marked = track.copyWith(enrichmentTried: true);
    await repository.upsert(marked);
    return marked;
  }

  Future<String?> _fetchArtwork(LibraryTrack track) async {
    final result = await artworkClient.lookup(
      artist: track.displayArtist,
      title: track.displayTitle,
      album: track.album,
    );
    if (result == null) return null;
    final bytes = await artworkClient.download(result.artworkUrl);
    if (bytes == null) return null;
    return _cacheArtwork(bytes);
  }

  /// Writes the lyrics next to the audio, so the match survives and other
  /// players can use it too.
  Future<String?> _writeLyricsBeside(
    LibraryTrack track,
    LyricsResult result,
  ) async {
    try {
      final audio = File(p.join(documentsDirectory.path, track.relPath));
      final stem = p.basenameWithoutExtension(audio.path);
      final target = File(p.join(audio.parent.path, '$stem.lrc'));
      await target.writeAsString(result.text, flush: true);
      return p.relative(target.path, from: documentsDirectory.path);
    } catch (_) {
      return null;
    }
  }

  Future<File?> _copyIntoDocuments(XFile file) async {    final bytes = await file.readAsBytes();
    final name = p.basename(file.name);
    var target = File(p.join(documentsDirectory.path, name));

    if (await target.exists()) {
      final existingBytes = await target.readAsBytes();
      if (contentHash(existingBytes) == contentHash(bytes)) return target;
      target = _uniqueTarget(name);
    }

    await target.writeAsBytes(bytes, flush: true);
    return target;
  }

  File _uniqueTarget(String name) {
    final extension = p.extension(name);
    final stem = p.basenameWithoutExtension(name);
    var counter = 1;
    var candidate = File(
      p.join(documentsDirectory.path, '$stem ($counter)$extension'),
    );
    while (candidate.existsSync()) {
      counter++;
      candidate = File(
        p.join(documentsDirectory.path, '$stem ($counter)$extension'),
      );
    }
    return candidate;
  }

  Future<String> _cacheArtwork(List<int> bytes) async {
    final directory = Directory(
      p.join(documentsDirectory.path, 'Artwork'),
    );
    if (!directory.existsSync()) {
      await directory.create(recursive: true);
    }
    final extension = _looksLikePng(bytes) ? 'png' : 'jpg';
    final file = File(
      p.join(directory.path, '${contentHash(bytes)}.$extension'),
    );
    if (!file.existsSync()) {
      await file.writeAsBytes(bytes, flush: true);
    }
    return p.relative(file.path, from: documentsDirectory.path);
  }

  static bool _looksLikePng(List<int> bytes) =>
      bytes.length > 4 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47;

  static String _extensionOf(String name) {
    final extension = p.extension(name);
    return extension.isEmpty ? '' : extension.substring(1).toLowerCase();
  }
}
