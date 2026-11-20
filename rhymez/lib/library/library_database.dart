/// The index database — one row per track.
library;

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

/// Opens and creates the library index.
class LibraryDatabase {
  LibraryDatabase(this.db);

  final Database db;

  static const int schemaVersion = 4;

  /// Opens the index in the app's documents directory, or at [path] when given.
  static Future<LibraryDatabase> open({String? path}) async {
    final dbPath =
        path ??
        p.join((await getApplicationDocumentsDirectory()).path, 'library.db');
    final db = await openDatabase(
      dbPath,
      version: schemaVersion,
      onCreate: (db, version) => createSchema(db),
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE track ADD COLUMN primaryArtist TEXT');
          await db.execute(
            'ALTER TABLE track ADD COLUMN parseVersion INTEGER DEFAULT 0',
          );
        }
        await createSchema(db);
      },
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
    );
    return LibraryDatabase(db);
  }

  /// The schema. Kept separate so tests can create the same table by hand.
  static Future<void> createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS library_preference (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS track (
        id TEXT PRIMARY KEY,
        relPath TEXT NOT NULL,
        fileName TEXT NOT NULL,
        ext TEXT,
        sizeBytes INTEGER DEFAULT 0,
        mtime REAL DEFAULT 0,
        durationMs INTEGER,
        artist TEXT,
        album TEXT,
        title TEXT,
        artistKey TEXT,
        year INTEGER,
        trackNo INTEGER,
        genre TEXT,
        artworkPath TEXT,
        lyricsSource TEXT,
        lyricsSynced INTEGER DEFAULT 0,
        lyricsPath TEXT,
        lyrics TEXT,
        matchConfidence REAL DEFAULT 0,
        needsReview INTEGER DEFAULT 0,
        enrichmentTried INTEGER DEFAULT 0,
        addedAt REAL DEFAULT 0,
        lastPlayedAt REAL,
        playCount INTEGER DEFAULT 0,
        primaryArtist TEXT,
        parseVersion INTEGER DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS track_artist (
        trackId TEXT NOT NULL,
        artistKey TEXT NOT NULL,
        artistName TEXT NOT NULL,
        isPrimary INTEGER DEFAULT 0,
        PRIMARY KEY (trackId, artistKey)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_track_artist ON track_artist (artistKey)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_track_artist ON track (artistKey)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_track_album ON track (album)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_track_relpath ON track (relPath)',
    );
  }

  Future<void> close() => db.close();
}
