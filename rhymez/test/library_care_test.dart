import 'dart:io';

import 'package:alaa_core/alaa_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhymez/library/import_service.dart';
import 'package:rhymez/library/library_database.dart';
import 'package:rhymez/library/library_models.dart';
import 'package:rhymez/library/library_repository.dart';
import 'package:rhymez/library/tag_reader.dart';
import 'package:rhymez/library/tag_writer.dart';
import 'test_database.dart';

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
  @override
  Future<bool> write({
    required String path,
    String? title,
    String? artist,
    String? album,
    int? year,
    List<int>? artwork,
  }) async => true;
}

Future<({LibraryRepository repository, Directory documents})> _setup() async {
  final db = await openTestDatabase();
  await LibraryDatabase.createSchema(db);

  final documents = await Directory.systemTemp.createTemp('rhymez-care');
  addTearDown(() => documents.delete(recursive: true));

  return (
    repository: LibraryRepository(LibraryDatabase(db)),
    documents: documents,
  );
}

ImportService _service(
  ({LibraryRepository repository, Directory documents}) setup,
) => ImportService(
  repository: setup.repository,
  tagReader: FixedTagReader(artist: 'Jazeek', title: 'Bla Bla'),
  documentsDirectory: setup.documents,
  tagWriter: RecordingTagWriter(),
);

Future<LibraryTrack> _import(ImportService service, Directory documents) async {
  final file = File('${documents.path}/song.mp3');
  await file.writeAsBytes([0, 1, 2, 3]);
  final track = await service.importFile(file);
  return track!;
}

void main() {
  test('a track whose file is gone leaves the library', () async {
    final setup = await _setup();
    final service = _service(setup);
    final track = await _import(service, setup.documents);
    expect((await setup.repository.allTracks()).length, 1);

    await File('${setup.documents.path}/song.mp3').delete();

    final removed = await service.purgeMissing();
    expect(removed, 1);
    expect(await setup.repository.allTracks(), isEmpty);
    expect(await setup.repository.artists(), isEmpty);
    expect(track.id, isNotEmpty);
  });

  test('deleting a song takes the file and the row with it', () async {
    final setup = await _setup();
    final service = _service(setup);
    final track = await _import(service, setup.documents);

    await service.deleteTrack(track);

    expect(File('${setup.documents.path}/song.mp3').existsSync(), isFalse);
    expect(await setup.repository.allTracks(), isEmpty);
  });

  test('removing a song from the library keeps the file', () async {
    final setup = await _setup();
    final service = _service(setup);
    final track = await _import(service, setup.documents);

    await service.deleteTrack(track, deleteFile: false);

    expect(File('${setup.documents.path}/song.mp3').existsSync(), isTrue);
    expect(await setup.repository.allTracks(), isEmpty);
  });

  test('clearing the cover cache empties it and lets the tracks look again', () async {
    final setup = await _setup();
    final service = _service(setup);
    final track = await _import(service, setup.documents);

    // A cover in the cache, as the enrichment would leave it.
    final cache = Directory('${setup.documents.path}/Artwork');
    await cache.create(recursive: true);
    final cover = File('${cache.path}/cover.jpg');
    await cover.writeAsBytes([1, 2, 3, 4]);
    await setup.repository.upsert(
      track.copyWith(artworkPath: 'Artwork/cover.jpg'),
    );

    final cleared = await service.clearArtworkCache();

    expect(cleared, 1);
    expect(cover.existsSync(), isFalse);
    final after = await setup.repository.allTracks();
    expect(after.single.artworkPath, isNull);
    expect(after.single.enrichmentTried, isFalse);
  });

  test('the length of a song is remembered', () async {
    final setup = await _setup();
    final service = _service(setup);
    final track = await _import(service, setup.documents);
    expect(track.duration, isNull);

    await setup.repository.updateDuration(track.id, 245000);

    final after = await setup.repository.allTracks();
    expect(after.single.duration, const Duration(milliseconds: 245000));
  });
}

