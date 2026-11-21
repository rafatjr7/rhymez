import 'dart:io';

import 'package:alaa_core/alaa_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhymez/library/import_service.dart';
import 'package:rhymez/library/library_database.dart';
import 'package:rhymez/library/library_repository.dart';
import 'package:rhymez/library/tag_reader.dart';
import 'package:rhymez/library/tag_writer.dart';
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

class RecordingTagWriter extends TagWriter {
  String? writtenTitle;
  String? writtenArtist;
  List<int>? writtenArtwork;

  @override
  Future<bool> write({
    required String path,
    String? title,
    String? artist,
    String? album,
    int? year,
    List<int>? artwork,
  }) async {
    writtenTitle = title;
    writtenArtist = artist;
    writtenArtwork = artwork;
    return true;
  }
}

Future<({LibraryRepository repository, Directory documents})> _setup() async {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;
  final db = await openDatabase(inMemoryDatabasePath);
  addTearDown(db.close);
  await LibraryDatabase.createSchema(db);

  final documents = await Directory.systemTemp.createTemp('rhymez-edit');
  addTearDown(() => documents.delete(recursive: true));

  return (
    repository: LibraryRepository(LibraryDatabase(db)),
    documents: documents,
  );
}

void main() {
  test('an edit changes the name, the artist and the album', () async {
    final setup = await _setup();
    final writer = RecordingTagWriter();
    final service = ImportService(
      repository: setup.repository,
      tagReader: FixedTagReader(artist: 'Jazeek', title: 'Bla Bla'),
      documentsDirectory: setup.documents,
      tagWriter: writer,
    );

    final file = File('${setup.documents.path}/song.mp3');
    await file.writeAsBytes([0, 1, 2, 3]);
    final track = await service.importFile(file);

    final edited = await service.editTrack(
      track: track!,
      title: 'Bla Bla (Remix)',
      artist: 'Jazeek, Luciano',
      album: 'After Hours',
    );

    expect(writer.writtenTitle, 'Bla Bla (Remix)');
    expect(writer.writtenArtist, 'Jazeek, Luciano');
    expect(edited!.title, 'Bla Bla (Remix)');
    expect(edited.album, 'After Hours');
    expect(edited.primaryArtist, 'Jazeek');

    final names = (await setup.repository.artists())
        .map((artist) => artist.name)
        .toList();
    expect(names, containsAll(['Jazeek', 'Luciano']));
  });

  test('a new cover is kept, and a removed cover stays away', () async {
    final setup = await _setup();
    final writer = RecordingTagWriter();
    final service = ImportService(
      repository: setup.repository,
      tagReader: FixedTagReader(artist: 'Jazeek', title: 'Bla Bla'),
      documentsDirectory: setup.documents,
      tagWriter: writer,
    );

    final file = File('${setup.documents.path}/song.mp3');
    await file.writeAsBytes([0, 1, 2, 3]);
    final track = await service.importFile(file);

    final withCover = await service.editTrack(
      track: track!,
      artwork: [1, 2, 3, 4],
    );
    expect(writer.writtenArtwork, [1, 2, 3, 4]);
    expect(withCover!.artworkPath, isNotNull);

    final withoutCover = await service.editTrack(
      track: withCover,
      artwork: const [],
    );
    expect(withoutCover!.artworkPath, isNull);
  });
}
