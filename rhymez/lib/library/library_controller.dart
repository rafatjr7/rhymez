/// Holds the library in memory and keeps the index in step with it.
library;

import 'dart:async';

import 'package:alaa_core/alaa_core.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'import_service.dart';
import 'library_collections.dart';
import 'library_models.dart';
import 'library_repository.dart';

/// Drives the library screen.
class LibraryController extends ChangeNotifier {
  LibraryController({required this.repository, required this.importService});

  final LibraryRepository repository;
  final ImportService importService;

  List<LibraryTrack> tracks = const [];
  List<ArtistSummary> artists = const [];
  List<AlbumSummary> albums = const [];
  bool loading = true;
  bool busy = false;
  String? message;

  final LibraryCollections collections = LibraryCollections();
  bool _collectionsLoaded = false;
  Future<void> _collectionWrite = Future.value();

  bool isFavorite(LibraryTrack track) =>
      collections.favorites.contains(track.id);

  List<LibraryTrack> playlistTracks(MusicPlaylist playlist) {
    final byId = {for (final track in tracks) track.id: track};
    return [
      for (final id in playlist.trackIds)
        if (byId[id] != null) byId[id]!,
    ];
  }

  Future<void> toggleFavorite(LibraryTrack track) async {
    if (!collections.favorites.remove(track.id)) {
      collections.favorites.add(track.id);
    }
    await _saveCollections();
  }

  Future<MusicPlaylist> createPlaylist(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('Enter a playlist name');
    final playlist = MusicPlaylist(
      id: '${DateTime.now().microsecondsSinceEpoch}-${collections.playlists.length}',
      name: trimmed,
    );
    collections.playlists.add(playlist);
    await _saveCollections();
    return playlist;
  }

  Future<void> addToPlaylist(MusicPlaylist playlist, LibraryTrack track) async {
    if (playlist.trackIds.contains(track.id)) return;
    playlist.trackIds.add(track.id);
    await _saveCollections();
  }

  Future<void> removeFromPlaylist(
    MusicPlaylist playlist,
    LibraryTrack track,
  ) async {
    playlist.trackIds.remove(track.id);
    await _saveCollections();
  }

  Future<void> deletePlaylist(MusicPlaylist playlist) async {
    collections.playlists.remove(playlist);
    await _saveCollections();
  }

  Future<void> _saveCollections() async {
    final snapshot = collections.encode();
    // Keep rapid heart taps and playlist changes in their original order.
    final write = _collectionWrite.then(
      (_) => repository.writePreference('collections', snapshot),
    );
    _collectionWrite = write.catchError((Object error) {
      message = 'Could not save your collection. Please try again.';
    });
    await _collectionWrite;
    notifyListeners();
  }

  Timer? _pollTimer;
  Timer? _lyricsRetryTimer;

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
    if (!_collectionsLoaded) {
      collections.restore(await repository.readPreference('collections'));
      _collectionsLoaded = true;
    }
    tracks = await repository.allTracks();
    artists = await repository.artists();
    albums = await repository.albums();
    loading = false;
    notifyListeners();
  }

  /// Fills in artwork and lyrics for tracks that are missing them.
  ///
  /// Runs in the background: the library is usable while this happens, and a
  /// failed lookup never blocks anything.
  Future<void> enrichMissing() async {
    final enriched = await importService.enrichPending();
    if (enriched > 0) await load();
  }

  /// Saves the details of a track — its name, its artists, its album and its
  /// cover — and puts them in the file itself.
  Future<bool> editTrack({
    required LibraryTrack track,
    String? title,
    String? artist,
    String? album,
    int? year,
    List<int>? artwork,
  }) async {
    final edited = await importService.editTrack(
      track: track,
      title: title,
      artist: artist,
      album: album,
      year: year,
      artwork: artwork,
    );
    if (edited == null) return false;
    await load();
    return true;
  }

  /// Cuts a piece out of a track and keeps it as a new song.
  Future<LibraryTrack?> trimTrack({
    required LibraryTrack track,
    required Duration start,
    required Duration end,
  }) async {
    final cut = await importService.trimTrack(
      track: track,
      start: start,
      end: end,
    );
    if (cut == null) return null;
    await load();
    return cut;
  }

  /// The covers a search finds for a track, for the user to choose from.
  Future<List<ArtworkResult>> searchArtwork({
    required String artist,
    required String title,
    String? album,
  }) {
    return importService.searchArtwork(
      artist: artist,
      title: title,
      album: album,
    );
  }

  /// Looks for files dropped into the documents folder, and for files that
  /// have gone away.
  Future<void> scanDocuments() async {
    final imported = await importService.scan();
    final removed = await importService.purgeMissing();
    if (imported > 0 || removed > 0) {
      await load();
      if (imported > 0) {
        unawaited(enrichMissing());
        unawaited(fillMissingDurations());
      }
    }
  }

  /// Fills in the length of the tracks whose tags did not carry one.
  Future<void> fillMissingDurations() async {
    final filled = await importService.fillMissingDurations();
    if (filled > 0) await load();
  }

  /// Deletes a track: the file and the row, or only the row.
  Future<bool> deleteTrack(
    LibraryTrack track, {
    bool deleteFile = true,
  }) async {
    final deleted = await importService.deleteTrack(
      track,
      deleteFile: deleteFile,
    );
    if (!deleted) return false;
    await load();
    return true;
  }

  /// Empties the cover cache and lets the tracks that used it look again.
  Future<int> clearArtworkCache() async {
    final cleared = await importService.clearArtworkCache();
    await load();
    if (cleared > 0) unawaited(enrichMissing());
    return cleared;
  }

  /// Watches the documents folder while the app is in front.
  void startPolling({Duration interval = const Duration(seconds: 5)}) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(interval, (_) => scanDocuments());
    _lyricsRetryTimer?.cancel();
    _lyricsRetryTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => enrichMissing(),
    );
  }

  void stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _lyricsRetryTimer?.cancel();
    _lyricsRetryTimer = null;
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
    _lyricsRetryTimer?.cancel();
    super.dispose();
  }
}
