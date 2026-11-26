/// Every query the library screen makes.
library;

import 'dart:convert';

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

  /// Requeue old failed lyric lookups once when installing the retry policy.
  /// Existing lyrics and metadata are left intact.
  Future<int> prepareLyricsRetries() async {
    if (await readPreference('lyrics_retry_policy') == '1') return 0;
    return _db.transaction<int>((txn) async {
      var changed = 0;
      final cached = await txn.query(
        'track',
        columns: ['id', 'lyrics'],
        where: "lyricsSource = 'lyrics_ovh' AND lyrics IS NOT NULL",
      );
      for (final row in cached) {
        final raw = row['lyrics'] as String;
        try {
          final data = jsonDecode(raw);
          if (data is Map &&
              data.length == 1 &&
              data['lyrics'] is String &&
              (data['lyrics'] as String).trim().isNotEmpty) {
            changed += await txn.update(
              'track',
              {'lyrics': (data['lyrics'] as String).trim()},
              where: 'id = ?',
              whereArgs: [row['id']],
            );
          }
        } on FormatException {
          /* already plain lyrics */
        }
      }
      changed += await txn.update('track', {
        'enrichmentTried': 0,
      }, where: "lyrics IS NULL OR TRIM(lyrics) = ''");
      await txn.insert('library_preference', {
        'key': 'lyrics_retry_policy',
        'value': '1',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      return changed;
    });
  }

  Future<void> setLyricsRetryAfter(String id, DateTime? notBefore) async {
    final key = 'lyrics_retry_after:$id';
    if (notBefore == null) {
      await _db.delete(
        'library_preference',
        where: 'key = ?',
        whereArgs: [key],
      );
    } else {
      await writePreference(key, notBefore.millisecondsSinceEpoch.toString());
    }
  }

  /// Update only lookup fields: do not replace featured-artist relationships or
  /// overwrite a metadata edit made while the network request was in flight.
  Future<bool> updateEnrichment(LibraryTrack track) async {
    final where = <String>['id = ?'];
    final args = <Object>[track.id];
    for (final entry in <String, Object?>{
      'title': track.title,
      'artist': track.artist,
      'album': track.album,
      'durationMs': track.durationMs,
    }.entries) {
      if (entry.value == null) {
        where.add('${entry.key} IS NULL');
      } else {
        where.add('${entry.key} = ?');
        args.add(entry.value!);
      }
    }
    final changed = await _db.update(
      'track',
      {
        'artworkPath': track.artworkPath,
        'lyrics': track.lyrics,
        'lyricsSynced': track.lyricsSynced ? 1 : 0,
        'lyricsSource': track.lyricsSource,
        'lyricsPath': track.lyricsPath,
        'enrichmentTried': track.enrichmentTried ? 1 : 0,
      },
      where: where.join(' AND '),
      whereArgs: args,
    );
    return changed > 0;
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
      await _db.insert('track_artist', {
        'trackId': track.id,
        'artistKey': key,
        'artistName': name,
        'isPrimary': 0,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }

  /// Removes a track and the artists it belonged to.
  Future<void> delete(String id) async {
    await _db.delete('track_artist', where: 'trackId = ?', whereArgs: [id]);
    await _db.delete('track', where: 'id = ?', whereArgs: [id]);
  }

  /// Removes every track that points at [relPath].
  ///
  /// Used when a file is replaced by another one — a video turned into an
  /// MP3, for instance — so the old file does not stay in the library.
  Future<void> deleteByRelPath(String relPath) async {
    final rows = await _db.query(
      'track',
      where: 'relPath = ?',
      whereArgs: [relPath],
    );
    for (final row in rows) {
      await delete(row['id']! as String);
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

  /// The tracks whose length the tags did not carry.
  Future<List<LibraryTrack>> pendingDurations({int limit = 25}) async {
    final rows = await _db.query(
      'track',
      where: 'durationMs IS NULL',
      orderBy: 'addedAt',
      limit: limit,
    );
    return rows.map(LibraryTrack.fromRow).toList();
  }

  /// Records the length of a track.
  Future<void> updateDuration(String id, int durationMs) async {
    await _db.update(
      'track',
      {'durationMs': durationMs},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Takes the cached cover away from a track, so it looks again.
  Future<void> clearArtwork(String id) async {
    await _db.update(
      'track',
      {'artworkPath': null, 'enrichmentTried': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// The tracks that are still missing artwork or lyrics.
  Future<List<LibraryTrack>> pendingEnrichment({
    int limit = 25,
    DateTime? now,
  }) async {
    // Filter deferred tracks before LIMIT so they cannot starve later imports.
    final rows = await _db.rawQuery(
      '''
      SELECT t.* FROM track t
      LEFT JOIN library_preference retry
        ON retry.key = 'lyrics_retry_after:' || t.id
      WHERE t.enrichmentTried = 0
        AND (t.artworkPath IS NULL OR t.lyrics IS NULL OR TRIM(t.lyrics) = '')
        AND (retry.value IS NULL OR CAST(retry.value AS INTEGER) <= ?)
      ORDER BY t.addedAt
      LIMIT ?
    ''',
      [(now ?? DateTime.now()).millisecondsSinceEpoch, limit],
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
