/// Every query the library screen makes.
library;

import 'package:sqflite/sqflite.dart';

import 'package:alaa_core/alaa_core.dart';

import 'library_database.dart';
import 'library_models.dart';

/// Reads and writes the library index.
class LibraryRepository {
  LibraryRepository(this._library);

  final LibraryDatabase _library;

  Database get _db => _library.db;

  Future<String?> readPreference(String key) async {
    final rows = await _db.query(
      'library_preference',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> writePreference(String key, String value) async {
    await _db.insert('library_preference', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Inserts or replaces a track, and the artists it belongs to.
  ///
  /// [featured] are the other artists named on the track. Each one gets a
  /// page of their own, so `Jazeek, Luciano` is listed under both.
  Future<void> upsert(
    LibraryTrack track, {
    List<String> featured = const [],
  }) async {
    await _db.insert(
      'track',
      track.toRow(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    await _db.delete(
      'track_artist',
      where: 'trackId = ?',
      whereArgs: [track.id],
    );

    final primary = track.primaryArtist ?? track.artist;
    final primaryKey = track.artistKey;
    if (primary != null && primaryKey != null && primaryKey.isNotEmpty) {
      await _db.insert('track_artist', {
        'trackId': track.id,
        'artistKey': primaryKey,
        'artistName': primary,
        'isPrimary': 1,
      });
    }

    for (final name in featured) {
      final key = artistGroupKey(name);
      if (key.isEmpty || key == primaryKey) continue;
      await _db.insert(
        'track_artist',
        {
          'trackId': track.id,
          'artistKey': key,
          'artistName': name,
          'isPrimary': 0,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
  }

  /// The whole library, ordered for display.
  Future<List<LibraryTrack>> allTracks() async {
    final rows = await _db.query(
      'track',
      orderBy:
          'artist COLLATE NOCASE, album COLLATE NOCASE, trackNo, title COLLATE NOCASE',
    );
    return rows.map(LibraryTrack.fromRow).toList();
  }

  /// One track by its relative path, if it is already indexed.
  Future<LibraryTrack?> trackByRelPath(String relPath) async {
    final rows = await _db.query(
      'track',
      where: 'relPath = ?',
      whereArgs: [relPath],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return LibraryTrack.fromRow(rows.first);
  }

  /// One track by id.
  Future<LibraryTrack?> trackById(String id) async {
    final rows = await _db.query(
      'track',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return LibraryTrack.fromRow(rows.first);
  }

  /// Every song by one artist.
  ///
  /// The lookup is by [artistKey], so `Motive`, `MOTIVE` and `Motive!` all land
  /// on the same page. Featured artists are on the page too.
  Future<List<LibraryTrack>> tracksByArtist(String artistKey) async {
    final rows = await _db.rawQuery(
      '''
        SELECT t.* FROM track t
        INNER JOIN track_artist ta ON ta.trackId = t.id
        WHERE ta.artistKey = ?
        ORDER BY t.album COLLATE NOCASE, t.trackNo, t.title COLLATE NOCASE
      ''',
      [artistKey],
    );
    return rows.map(LibraryTrack.fromRow).toList();
  }

  /// Every song on one album.
  Future<List<LibraryTrack>> tracksByAlbum(String album) async {
    final rows = await _db.query(
      'track',
      where: 'album = ? COLLATE NOCASE',
      whereArgs: [album],
      orderBy: 'trackNo, title COLLATE NOCASE',
    );
    return rows.map(LibraryTrack.fromRow).toList();
  }

  /// One page per artist.
  ///
  /// Every artist named on a track gets a page — the one the track is filed
  /// under and the ones it features.
  Future<List<ArtistSummary>> artists() async {
    final rows = await _db.rawQuery('''
      SELECT artistKey AS key,
             MIN(artistName) AS name,
             COUNT(DISTINCT trackId) AS trackCount
      FROM track_artist
      WHERE artistKey IS NOT NULL AND artistKey != ''
      GROUP BY artistKey
      ORDER BY name COLLATE NOCASE
    ''');
    return rows
        .map(
          (row) => ArtistSummary(
            key: row['key']! as String,
            name: (row['name'] as String?) ?? 'Unknown Artist',
            trackCount: (row['trackCount'] as int?) ?? 0,
          ),
        )
        .toList();
  }

  /// One entry per album.
  Future<List<AlbumSummary>> albums() async {
    final rows = await _db.rawQuery('''
      SELECT album AS name,
             MIN(artist) AS artist,
             COUNT(*) AS trackCount
      FROM track
      WHERE album IS NOT NULL AND album != ''
      GROUP BY album COLLATE NOCASE
      ORDER BY name COLLATE NOCASE
    ''');
    return rows
        .map(
          (row) => AlbumSummary(
            name: (row['name'] as String?) ?? 'Unknown Album',
            artist: row['artist'] as String?,
            trackCount: (row['trackCount'] as int?) ?? 0,
          ),
        )
        .toList();
  }

  /// Free-text search across title, artist and album.
  Future<List<LibraryTrack>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return allTracks();
    final pattern = '%$trimmed%';
    final rows = await _db.query(
      'track',
      where: 'title LIKE ? OR artist LIKE ? OR album LIKE ?',
      whereArgs: [pattern, pattern, pattern],
      orderBy: 'artist COLLATE NOCASE, album COLLATE NOCASE, trackNo',
    );
    return rows.map(LibraryTrack.fromRow).toList();
  }

  /// The tracks the pipeline was not sure about.
  Future<List<LibraryTrack>> needsReview() async {
    final rows = await _db.query(
      'track',
      where: 'needsReview = 1',
      orderBy: 'artist COLLATE NOCASE, title COLLATE NOCASE',
    );
    return rows.map(LibraryTrack.fromRow).toList();
  }

  /// The tracks that are still missing artwork or lyrics.
  Future<List<LibraryTrack>> pendingEnrichment({int limit = 25}) async {
    final rows = await _db.query(
      'track',
      where: 'enrichmentTried = 0 AND (artworkPath IS NULL OR lyrics IS NULL)',
      orderBy: 'addedAt',
      limit: limit,
    );
    return rows.map(LibraryTrack.fromRow).toList();
  }

  /// Records that a track was played.
  Future<void> markPlayed(String id) async {
    await _db.rawUpdate(
      'UPDATE track SET playCount = playCount + 1, lastPlayedAt = ? WHERE id = ?',
      [DateTime.now().millisecondsSinceEpoch / 1000, id],
    );
  }
}
