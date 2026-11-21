import 'dart:io';
import 'dart:typed_data';

import 'package:alaa_core/alaa_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhymez/library/import_service.dart';
import 'package:rhymez/library/library_database.dart';
import 'package:rhymez/library/library_repository.dart';
import 'package:rhymez/library/tag_reader.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class FixedTagReader extends TagReader {
  FixedTagReader({required this.artist, required this.title});

  final String artist;
  final String title;

  @override
  Future<TrackReadResult> read(String path, {required String fileName}) async {
    final parts = splitFeaturedArtists(artist);
    return TrackReadResult(
      metadata: TrackMetadata(
        artist: artist,
        title: title,
        album: 'Night Shift',
        source: MetadataSource.embeddedTag,
      ),
      confidence: 1,
      primaryArtist: parts.primary,
      featuredArtists: parts.featured,
    );
  }
}

class RecordingArtworkClient extends ArtworkClient {
  final List<String> asked = [];
  String? chosen;

  @override
  Future<List<ArtworkResult>> lookupAll({
    required String artist,
    required String title,
    String? album,
  }) async {
    asked.add(artist);
    if (artist != 'Jazeek') return const [];
    return const [
      ArtworkResult(
        artworkUrl: 'https://example.test/live.jpg',
        artistName: 'Jazeek',
        trackName: 'Bla Bla (Live)',
      ),
      ArtworkResult(
        artworkUrl: 'https://example.test/cover.jpg',
        artistName: 'Jazeek',
        trackName: 'Bla Bla',
      ),
    ];
  }

  @override
  Future<Uint8List?> download(String artworkUrl) async {
    chosen = artworkUrl;
    return Uint8List.fromList([1, 2, 3, 4]);
  }
}

Future<Directory> _documents() async {
  final directory = await Directory.systemTemp.createTemp('rhymez-artists');
  addTearDown(() => directory.delete(recursive: true));
  return directory;
}

Future<({LibraryRepository repository, Database db})> _repository() async {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;
  final db = await openDatabase(inMemoryDatabasePath);
  addTearDown(db.close);
  await LibraryDatabase.createSchema(db);
  return (repository: LibraryRepository(LibraryDatabase(db)), db: db);
}

void main() {
  test('a comma list of artists becomes one page per artist', () async {
    final dbRef = await _repository();
    final repository = dbRef.repository;
    final documents = await _documents();
    final service = ImportService(
      repository: repository,
      tagReader: FixedTagReader(
        artist: 'Jazeek, Luciano, Miksu & Macloud',
        title: 'Bla Bla',
      ),
      documentsDirectory: documents,
    );

    final file = File('${documents.path}/song.mp3');
    await file.writeAsBytes([0, 1, 2, 3]);
    final track = await service.importFile(file);

    expect(track!.artist, 'Jazeek, Luciano, Miksu & Macloud');
    expect(track.primaryArtist, 'Jazeek');
    expect(track.artistKey, 'jazeek');

    final names = (await repository.artists()).map((a) => a.name).toList();
    expect(names, containsAll(['Jazeek', 'Luciano', 'Miksu & Macloud']));

    final featured = await repository.tracksByArtist('luciano');
    expect(featured.single.displayTitle, 'Bla Bla');
  });

  test('artwork is looked up under the first artist', () async {
    final dbRef = await _repository();
    final repository = dbRef.repository;
    final documents = await _documents();
    final artwork = RecordingArtworkClient();
    final service = ImportService(
      repository: repository,
      tagReader: FixedTagReader(
        artist: 'Jazeek, Luciano, Miksu & Macloud',
        title: 'Bla Bla',
      ),
      documentsDirectory: documents,
      artworkClient: artwork,
    );

    final file = File('${documents.path}/song.mp3');
    await file.writeAsBytes([0, 1, 2, 3]);
    final track = await service.importFile(file);

    final enriched = await service.enrich(track!);
    expect(artwork.asked.first, 'Jazeek');
    expect(enriched!.artworkPath, isNotNull);
  });

  test('the cover of the right recording wins over the first hit', () async {
    final dbRef = await _repository();
    final repository = dbRef.repository;
    final documents = await _documents();
    final artwork = RecordingArtworkClient();
    final service = ImportService(
      repository: repository,
      tagReader: FixedTagReader(artist: 'Jazeek', title: 'Bla Bla'),
      documentsDirectory: documents,
      artworkClient: artwork,
    );

    final file = File('${documents.path}/song.mp3');
    await file.writeAsBytes([0, 1, 2, 3]);
    final track = await service.importFile(file);

    await service.enrich(track!);
    expect(artwork.chosen, 'https://example.test/cover.jpg');
  });

  test('a track read under older rules is read again', () async {
    final dbRef = await _repository();
    final repository = dbRef.repository;
    final documents = await _documents();
    final service = ImportService(
      repository: repository,
      tagReader: FixedTagReader(
        artist: 'Jazeek, Luciano, Miksu & Macloud',
        title: 'Bla Bla',
      ),
      documentsDirectory: documents,
    );

    final file = File('${documents.path}/song.mp3');
    await file.writeAsBytes([0, 1, 2, 3]);
    final track = await service.importFile(file);
    expect(track!.parseVersion, ImportService.metadataVersion);

    await dbRef.db.update(
      'track',
      {'parseVersion': 0, 'primaryArtist': null, 'artistKey': 'jazeek, luciano'},
      where: 'id = ?',
      whereArgs: [track.id],
    );

    final reread = await service.importFile(file);
    expect(reread!.primaryArtist, 'Jazeek');
    expect(reread.artistKey, 'jazeek');
    expect(reread.enrichmentTried, isFalse);
  });
}


