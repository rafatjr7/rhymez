/// Getting music into the app, and into the index.
///
/// One route: `On My iPhone / Rhymez` in Explorer — the user drops files into
/// the app's documents folder and the scanner notices them.
///
/// The pipeline reads the tags, falls back to the filename, finds the sidecars
/// that belong to the track, and writes one index row.
library;

import 'dart:convert';
import 'dart:io';

import 'package:alaa_core/alaa_core.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;

import '../converter/audio_converter.dart';
import 'library_models.dart';
import 'library_repository.dart';
import 'tag_reader.dart';
import 'tag_writer.dart';

/// Imports files into the library.
class ImportService {
  ImportService({
    required this.repository,
    required this.tagReader,
    required this.documentsDirectory,
    ArtworkClient? artworkClient,
    LyricsClient? lyricsClient,
    AudioConverter? converter,
    TagWriter? tagWriter,
    DateTime Function()? now,
  }) : artworkClient = artworkClient ?? ArtworkClient(),
       lyricsClient = lyricsClient ?? LyricsClient(),
       converter = converter ?? AudioConverter(),
       tagWriter = tagWriter ?? TagWriter(),
       _now = now ?? DateTime.now;

  final LibraryRepository repository;
  final TagReader tagReader;
  final Directory documentsDirectory;
  final ArtworkClient artworkClient;
  final LyricsClient lyricsClient;
  final AudioConverter converter;
  final TagWriter tagWriter;
  final DateTime Function() _now;
  Future<int>? _enrichmentInProgress;
  DateTime? _lyricsServiceRetryAfter;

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

  /// Which version of the naming rules the index was written with.
  ///
  /// When this changes, every track is read again, so a library that was
  /// indexed under the old rules catches up by itself.
  static const int metadataVersion = 1;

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

  /// Removes the tracks whose files are gone.
  ///
  /// A file the user deletes in the Files app must leave the library too,
  /// otherwise the song stays in the list forever, with no way to play it and
  /// a second copy appearing when the same song is imported again.
  Future<int> purgeMissing() async {
    final tracks = await repository.allTracks();
    var removed = 0;
    for (final track in tracks) {
      final file = File(p.join(documentsDirectory.path, track.relPath));
      if (file.existsSync()) continue;
      await repository.delete(track.id);
      removed++;
    }
    return removed;
  }

  /// Deletes a track.
  ///
  /// With [deleteFile] the file goes too; without it only the library's copy
  /// of it goes, and the music stays on the phone.
  Future<bool> deleteTrack(LibraryTrack track, {bool deleteFile = true}) async {
    if (deleteFile) {
      final file = File(p.join(documentsDirectory.path, track.relPath));
      try {
        if (file.existsSync()) await file.delete();
      } catch (_) {
        // A file that will not go stays on the phone; the row goes anyway.
      }
    }
    await repository.delete(track.id);
    return true;
  }

  /// Fills in the length of the tracks whose tags did not carry one.
  ///
  /// The file itself knows how long it is, so the player is asked to open it
  /// and measure. A file the player cannot decode is left alone.
  Future<int> fillMissingDurations({int limit = 25}) async {
    final pending = await repository.pendingDurations(limit: limit);
    if (pending.isEmpty) return 0;
    var filled = 0;
    final player = AudioPlayer();
    try {
      for (final track in pending) {
        final file = File(p.join(documentsDirectory.path, track.relPath));
        if (!file.existsSync()) continue;
        try {
          final duration = await player.setFilePath(file.path);
          if (duration == null) continue;
          await repository.updateDuration(track.id, duration.inMilliseconds);
          filled++;
        } catch (_) {
          // A file the player cannot open keeps no length.
        }
      }
    } finally {
      await player.dispose();
    }
    return filled;
  }

  /// Empties the cover cache.
  ///
  /// The cached covers are gone, and the tracks that used them look again, so
  /// the library ends up with fresh covers rather than with none.
  Future<int> clearArtworkCache() async {
    final directory = Directory(p.join(documentsDirectory.path, 'Artwork'));
    var cleared = 0;
    if (directory.existsSync()) {
      try {
        for (final entity in directory.listSync()) {
          try {
            entity.deleteSync();
            cleared++;
          } catch (_) {
            // A file that will not go simply stays.
          }
        }
      } catch (_) {
        // A directory that cannot be listed cannot be emptied.
      }
    }

    for (final track in await repository.allTracks()) {
      final path = track.artworkPath;
      if (path == null || !path.startsWith('Artwork/')) continue;
      await repository.clearArtwork(track.id);
    }
    return cleared;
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
    final unchanged =
        existing != null &&
        existing.sizeBytes == stat.size &&
        existing.mtime == mtime;
    if (unchanged && existing.parseVersion == metadataVersion) {
      return existing;
    }

    var fileName = p.basename(file.path);
    var read = await tagReader.read(file.path, fileName: fileName);

    if (videoExtensions.contains(_extensionOf(fileName))) {
      final converted = await _convertVideo(file, read);
      if (converted != null) {
        // The video is gone now, so its row goes with it. Otherwise the song
        // would be in the library twice: once as the video, once as the song.
        await repository.deleteByRelPath(relPath);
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
        final text = _unwrapLegacyLyrics(await lyricFile.readAsString());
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
    final primaryArtist = read.primaryArtist ?? artist;
    final artistKey = primaryArtist == null
        ? null
        : artistGroupKey(primaryArtist);
    final metadataChanged =
        existing != null &&
        (existing.artist != artist ||
            existing.title != read.metadata.title ||
            existing.primaryArtist != primaryArtist);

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
      artistKey: artistKey,
      primaryArtist: primaryArtist,
      parseVersion: metadataVersion,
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
      enrichmentTried: metadataChanged
          ? false
          : (existing?.enrichmentTried ?? false),
      addedAt:
          existing?.addedAt ?? DateTime.now().millisecondsSinceEpoch / 1000,
      lastPlayedAt: existing?.lastPlayedAt,
      playCount: existing?.playCount ?? 0,
    );

    await repository.upsert(track, featured: read.featuredArtists);
    if (metadataChanged) await repository.setLyricsRetryAfter(track.id, null);
    return track;
  }

  /// Saves the details of a track: its name, its artists, its album and its
  /// cover.
  ///
  /// The edit is written into the file itself, so it survives a re-read and
  /// travels with the song to any other player. The index is updated to
  /// match, and the artists are re-split the same way the importer splits
  /// them.
  ///
  /// [artwork] is the new cover: null keeps the one the track has, an empty
  /// list takes it away.
  Future<LibraryTrack?> editTrack({
    required LibraryTrack track,
    String? title,
    String? artist,
    String? album,
    int? year,
    List<int>? artwork,
  }) async {
    final file = File(p.join(documentsDirectory.path, track.relPath));
    if (!file.existsSync()) return null;

    final newTitle = _cleanOrNull(title);
    final newArtist = _cleanOrNull(artist);
    final newAlbum = _cleanOrNull(album);

    final parts = newArtist == null ? null : splitFeaturedArtists(newArtist);
    final primaryArtist = parts?.primary.isEmpty ?? true
        ? null
        : parts?.primary;
    final featured = parts?.featured ?? const <String>[];

    final written = await tagWriter.write(
      path: file.path,
      title: newTitle,
      artist: newArtist,
      album: newAlbum,
      year: year,
      artwork: artwork,
    );
    if (!written) return null;

    var artworkPath = track.artworkPath;
    if (artwork != null) {
      artworkPath = artwork.isEmpty ? null : await _cacheArtwork(artwork);
    }

    final stat = file.statSync();
    final edited = LibraryTrack(
      id: track.id,
      relPath: track.relPath,
      fileName: track.fileName,
      ext: track.ext,
      sizeBytes: stat.size,
      mtime: stat.modified.millisecondsSinceEpoch / 1000,
      durationMs: track.durationMs,
      artist: newArtist,
      album: newAlbum,
      title: newTitle,
      artistKey: primaryArtist == null ? null : artistGroupKey(primaryArtist),
      primaryArtist: primaryArtist,
      parseVersion: metadataVersion,
      year: year ?? track.year,
      trackNo: track.trackNo,
      genre: track.genre,
      artworkPath: artworkPath,
      lyricsSource: track.lyricsSource,
      lyricsSynced: track.lyricsSynced,
      lyricsPath: track.lyricsPath,
      lyrics: track.lyrics,
      matchConfidence: 1,
      needsReview: false,
      enrichmentTried: track.hasLyrics && artworkPath == null,
      addedAt: track.addedAt,
      lastPlayedAt: track.lastPlayedAt,
      playCount: track.playCount,
    );

    await repository.upsert(edited, featured: featured);
    await repository.setLyricsRetryAfter(edited.id, null);
    return edited;
  }

  static String? _cleanOrNull(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  /// Cuts a piece out of a track and keeps it as a new song.
  ///
  /// The cut is written next to the original as an MP3, with the tags and the
  /// cover of the song it came from, and it is indexed as a song of its own.
  /// The original is left alone.
  Future<LibraryTrack?> trimTrack({
    required LibraryTrack track,
    required Duration start,
    required Duration end,
  }) async {
    final source = File(p.join(documentsDirectory.path, track.relPath));
    if (!source.existsSync()) return null;

    final outputPath = AudioConverter.trimmedPathFor(source.path);
    final artwork = track.artworkPath == null
        ? null
        : p.join(documentsDirectory.path, track.artworkPath!);

    final result = await converter.trim(
      source.path,
      outputPath: outputPath,
      start: start,
      end: end,
      title: track.title,
      artist: track.artist,
      album: track.album,
      trackNumber: track.trackNo,
      artworkPath: artwork != null && File(artwork).existsSync()
          ? artwork
          : null,
    );
    if (!result.ok) return null;

    final cut = await importFile(File(result.outputPath));
    if (cut == null) return null;

    final named = cut.copyWith(
      title: track.title == null ? 'Cut' : '${track.title} (cut)',
      parseVersion: metadataVersion,
    );
    final parts = named.artist == null
        ? null
        : splitFeaturedArtists(named.artist!);
    await repository.upsert(named, featured: parts?.featured ?? const []);
    return named;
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
  /// is not looked up on every poll. Temporary errors are retried later.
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

    var retryLyrics = false;
    DateTime? lyricsRetryAfter;
    if (lyrics == null || lyrics.trim().isEmpty) {
      final outcome = await lyricsClient.lookupWithStatus(
        artist: track.displayArtist,
        title: track.displayTitle,
        album: track.album,
        duration: track.duration,
      );
      final result = outcome.lyrics;
      if (outcome.temporaryFailure || outcome.retryAfter.isNotEmpty) {
        _lyricsServiceRetryAfter = _nextLyricsAttempt(outcome);
        await repository.writePreference(
          'lyrics_service_retry_after',
          _lyricsServiceRetryAfter!.millisecondsSinceEpoch.toString(),
        );
      }
      if (result != null) {
        lyrics = result.text;
        lyricsSynced = result.synced;
        lyricsSource = result.sourceName;
        lyricsPath = await _writeLyricsBeside(track, result);
      } else if (!outcome.instrumental) {
        retryLyrics = true;
        lyricsRetryAfter = _nextLyricsAttempt(outcome);
      }
    }

    final enriched = track.copyWith(
      artworkPath: artworkPath,
      lyrics: lyrics,
      lyricsSynced: lyricsSynced,
      lyricsSource: lyricsSource,
      lyricsPath: lyricsPath,
      enrichmentTried: !retryLyrics,
    );
    if (!await repository.updateEnrichment(enriched)) {
      return repository.trackById(track.id);
    }
    await repository.setLyricsRetryAfter(track.id, lyricsRetryAfter);
    return enriched;
  }

  /// Enriches every track that is still missing artwork or lyrics.
  Future<int> enrichPending({int limit = 25}) {
    return _enrichmentInProgress ??= _enrichPending(
      limit: limit,
    ).whenComplete(() => _enrichmentInProgress = null);
  }

  Future<int> _enrichPending({required int limit}) async {
    final recovered = await repository.prepareLyricsRetries();
    final saved = int.tryParse(
      await repository.readPreference('lyrics_service_retry_after') ?? '',
    );
    _lyricsServiceRetryAfter = saved == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(saved);
    if (_lyricsServiceRetryAfter?.isAfter(_now()) ?? false) return recovered;
    final pending = await repository.pendingEnrichment(
      limit: limit,
      now: _now(),
    );
    var enriched = recovered;
    for (final track in pending) {
      final result = await enrich(track);
      if (result != null) enriched++;
      // Honor service backoff for the whole batch, not just the failed song.
      if (_lyricsServiceRetryAfter?.isAfter(_now()) ?? false) break;
    }
    return enriched;
  }

  DateTime _nextLyricsAttempt(LyricsLookupOutcome outcome) {
    final now = _now();
    var next = now.add(
      outcome.temporaryFailure
          ? const Duration(minutes: 5)
          : const Duration(days: 1),
    );
    for (final header in outcome.retryAfter) {
      DateTime? requested;
      final seconds = int.tryParse(header.trim());
      if (seconds != null && seconds >= 0) {
        requested = now.add(Duration(seconds: seconds));
      } else {
        try {
          requested = HttpDate.parse(header);
        } catch (_) {
          /* invalid header: use default */
        }
      }
      if (requested != null && requested.isAfter(next)) next = requested;
    }
    return next;
  }

  /// Older versions wrote the entire lyrics.ovh JSON response to the sidecar.
  /// Read that exact wrapper as lyrics without modifying the user's file.
  static String _unwrapLegacyLyrics(String raw) {
    try {
      final data = jsonDecode(raw);
      if (data is Map &&
          data.length == 1 &&
          data['lyrics'] is String &&
          (data['lyrics'] as String).trim().isNotEmpty) {
        return (data['lyrics'] as String).trim();
      }
    } on FormatException {
      /* ordinary LRC/plain lyrics */
    }
    return raw;
  }

  Future<LibraryTrack> _markTried(LibraryTrack track) async {
    final marked = track.copyWith(enrichmentTried: true);
    await repository.upsert(marked);
    return marked;
  }

  Future<String?> _fetchArtwork(LibraryTrack track) async {
    // The first artist is the one the song is by; the rest are on the track
    // too, and the shopfronts know the song under its first name.
    final artists = <String>[
      if (track.primaryArtist != null) track.primaryArtist!,
      if (track.hasArtist) track.displayArtist,
    ];
    for (final artist in artists.toSet()) {
      final hit = await _bestArtwork(track, artist);
      if (hit == null) continue;
      final bytes = await artworkClient.download(hit.artworkUrl);
      if (bytes == null) continue;
      return _cacheArtwork(bytes);
    }
    return null;
  }

  /// The cover that belongs to this song.
  ///
  /// A search by name returns the neighbourhood, not the address: the live
  /// take, the remix, the song of the same name by somebody else. The hit
  /// whose artist and title line up with the track wins; the search's own
  /// order is only used when nothing lines up, because a cover is better than
  /// no cover.
  Future<ArtworkResult?> _bestArtwork(LibraryTrack track, String artist) async {
    final hits = await artworkClient.lookupAll(
      artist: artist,
      title: track.displayTitle,
      album: track.album,
    );
    if (hits.isEmpty) return null;
    for (final hit in hits) {
      if (songMatches(
        artist: artist,
        title: track.displayTitle,
        hitArtist: hit.artistName,
        hitTitle: hit.trackName,
      )) {
        return hit;
      }
    }
    return hits.first;
  }

  /// The covers a search finds for a track, for the user to choose from.
  Future<List<ArtworkResult>> searchArtwork({
    required String artist,
    required String title,
    String? album,
  }) {
    return artworkClient.lookupAll(artist: artist, title: title, album: album);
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

  Future<String> _cacheArtwork(List<int> bytes) async {
    final directory = Directory(p.join(documentsDirectory.path, 'Artwork'));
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
