/// Holds the library in memory and keeps the index in step with it.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../youtube/youtube_downloader.dart';
import 'import_service.dart';
import 'library_models.dart';
import 'library_repository.dart';

/// Drives the library screen.
class LibraryController extends ChangeNotifier {
  LibraryController({
    required this.repository,
    required this.importService,
    YouTubeDownloader? youtubeDownloader,
  }) : youtubeDownloader = youtubeDownloader ?? YouTubeDownloader();

  final LibraryRepository repository;
  final ImportService importService;
  final YouTubeDownloader youtubeDownloader;

  List<LibraryTrack> tracks = const [];
  List<ArtistSummary> artists = const [];
  List<AlbumSummary> albums = const [];
  bool loading = true;
  bool busy = false;
  String? message;

  Timer? _pollTimer;

  /// The app's documents directory, where everything lives.
  String get documentsPath => importService.documentsDirectory.path;

  /// Turns a stored relative path into one the UI can open.
  String? resolve(String? relativePath) {
    if (relativePath == null || relativePath.isEmpty) return null;
    return p.join(documentsPath, relativePath);
  }

  /// The absolute path of a track's audio file.
  String pathOf(LibraryTrack track) => p.join(documentsPath, track.relPath);

  Future<void> load() async {
    tracks = await repository.allTracks();
    artists = await repository.artists();
    albums = await repository.albums();
    loading = false;
    notifyListeners();
  }

  Future<void> importFromPicker() async {
    busy = true;
    notifyListeners();
    var imported = 0;
    try {
      imported = await importService.pickAndImport();
    } finally {
      busy = false;
    }
    message = imported == 0
        ? 'Nothing new was imported'
        : 'Imported $imported track${imported == 1 ? '' : 's'}';
    await load();
    unawaited(enrichMissing());
  }

  /// Fills in artwork and lyrics for tracks that are missing them.
  ///
  /// Runs in the background: the library is usable while this happens, and a
  /// failed lookup never blocks anything.
  Future<void> enrichMissing() async {
    final enriched = await importService.enrichPending();
    if (enriched > 0) await load();
  }

  /// Downloads the song at a YouTube link and adds it to the library.
  Future<void> downloadFromYouTube(String url) async {
    busy = true;
    message = null;
    notifyListeners();

    try {
      final directory = Directory(p.join(documentsPath, 'YouTube'));
      final download = await youtubeDownloader.download(
        url,
        targetDirectory: directory,
      );
      await importService.importFile(File(download.path));
      message = 'Added ${download.title}';
      await load();
      unawaited(enrichMissing());
    } on YouTubeDownloadException catch (error) {
      message = error.message;
    } catch (_) {
      message = 'That download did not work';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Looks for files dropped into the documents folder.
  Future<void> scanDocuments() async {
    final imported = await importService.scan();
    if (imported > 0) await load();
  }

  /// Watches the documents folder while the app is in front.
  void startPolling({Duration interval = const Duration(seconds: 5)}) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(interval, (_) => scanDocuments());
  }

  void stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<List<LibraryTrack>> tracksByArtist(String artistKey) =>
      repository.tracksByArtist(artistKey);

  Future<List<LibraryTrack>> tracksByAlbum(String album) =>
      repository.tracksByAlbum(album);

  Future<List<LibraryTrack>> search(String query) => repository.search(query);

  Future<List<LibraryTrack>> needsReview() => repository.needsReview();

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }
}
