import 'dart:io';
import 'dart:convert';

import 'package:alaa_core/alaa_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhymez/library/import_service.dart';
import 'package:rhymez/library/library_controller.dart';
import 'package:rhymez/library/library_database.dart';
import 'package:rhymez/library/library_models.dart';
import 'package:rhymez/library/library_repository.dart';
import 'package:rhymez/library/tag_reader.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class StubLyrics extends LyricsClient {
  StubLyrics(this.responses, {this.beforeResponse});
  final List<LyricsLookupOutcome> responses;
  final Future<void> Function()? beforeResponse;
  int calls = 0;
  @override
  Future<LyricsLookupOutcome> lookupWithStatus({
    required String artist,
    required String title,
    String? album,
    Duration? duration,
  }) async {
    if (beforeResponse != null) await beforeResponse!();
    return responses[calls++];
  }
}

const found = LyricsLookupOutcome(
  lyrics: LyricsResult(
    text: '[00:01.00]Words',
    synced: true,
    source: LyricsSource.lrclib,
  ),
);

LibraryTrack track(String id, {bool tried = false, String? lyrics}) =>
    LibraryTrack(
      id: id,
      relPath: '$id.mp3',
      fileName: '$id.mp3',
      title: id,
      artist: 'Artist',
      primaryArtist: 'Artist',
      artistKey: 'artist',
      album: 'Album',
      artworkPath: 'cover.jpg',
      enrichmentTried: tried,
      lyrics: lyrics,
    );

Future<({LibraryRepository repo, Directory docs})> setup() async {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;
  final db = await openDatabase(inMemoryDatabasePath);
  await LibraryDatabase.createSchema(db);
  addTearDown(db.close);
  final docs = await Directory.systemTemp.createTemp('rhymez-lyrics-');
  addTearDown(() => docs.delete(recursive: true));
  return (repo: LibraryRepository(LibraryDatabase(db)), docs: docs);
}

ImportService service(
  LibraryRepository repo,
  Directory docs,
  LyricsClient lyrics,
  DateTime Function() now,
) => ImportService(
  repository: repo,
  tagReader: TagReader(),
  documentsDirectory: docs,
  lyricsClient: lyrics,
  now: now,
);

class CountingImports extends ImportService {
  CountingImports(LibraryRepository repo, Directory docs)
    : super(repository: repo, tagReader: TagReader(), documentsDirectory: docs);
  int calls = 0;
  @override
  Future<int> enrichPending({int limit = 25}) async {
    calls++;
    return 0;
  }
}

void main() {
  test(
    'old failed rows retry after backoff, including after service recreation',
    () async {
      final s = await setup();
      var now = DateTime.utc(2026, 11, 21);
      final client = StubLyrics([
        const LyricsLookupOutcome(temporaryFailure: true),
        found,
      ]);
      await s.repo.upsert(track('Song', tried: true));
      final first = service(s.repo, s.docs, client, () => now);
      await first.enrichPending();
      expect(client.calls, 1);
      expect((await s.repo.trackById('Song'))!.enrichmentTried, isFalse);
      final restarted = service(s.repo, s.docs, client, () => now);
      await restarted.enrichPending();
      expect(client.calls, 1);
      now = now.add(const Duration(minutes: 5));
      await restarted.enrichPending();
      expect(client.calls, 2);
      final saved = (await s.repo.trackById('Song'))!;
      expect(saved.lyrics, '[00:01.00]Words');
      expect(saved.enrichmentTried, isTrue);
      expect(await s.repo.readPreference('lyrics_retry_after:Song'), isNull);
    },
  );

  test('Retry-After defers the entire batch and survives restarts', () async {
    final s = await setup();
    var now = DateTime.utc(2026, 11, 21);
    final client = StubLyrics([
      LyricsLookupOutcome(
        temporaryFailure: true,
        retryAfter: [HttpDate.format(now.add(const Duration(hours: 1)))],
      ),
      found,
      found,
    ]);
    await s.repo.upsert(track('A'));
    await s.repo.upsert(track('B'));
    await service(s.repo, s.docs, client, () => now).enrichPending();
    expect(client.calls, 1);
    now = now.add(const Duration(minutes: 6));
    await service(s.repo, s.docs, client, () => now).enrichPending();
    expect(client.calls, 1);
    now = now.add(const Duration(hours: 1));
    await service(s.repo, s.docs, client, () => now).enrichPending();
    expect(client.calls, 3);
  });

  test(
    'no-match caching does not starve the next song at a batch limit of one',
    () async {
      final s = await setup();
      final now = DateTime.utc(2026, 11, 21);
      final client = StubLyrics([const LyricsLookupOutcome(), found]);
      await s.repo.upsert(track('A'));
      await s.repo.upsert(track('B'));
      final imports = service(s.repo, s.docs, client, () => now);
      await imports.enrichPending(limit: 1);
      await imports.enrichPending(limit: 1);
      expect(client.calls, 2);
      expect((await s.repo.trackById('B'))!.hasLyrics, isTrue);
      expect(await s.repo.pendingEnrichment(now: now), isEmpty);
      expect(
        (await s.repo.pendingEnrichment(
          now: now.add(const Duration(days: 1)),
        )).single.id,
        'A',
      );
    },
  );

  test('lyrics enrichment preserves featured-artist relationships', () async {
    final s = await setup();
    final song = track('Song');
    await s.repo.upsert(song, featured: ['Guest']);
    await service(
      s.repo,
      s.docs,
      StubLyrics([found]),
      DateTime.now,
    ).enrichPending();
    expect((await s.repo.tracksByArtist('guest')).single.id, song.id);
  });

  test(
    'a metadata edit during lookup is not overwritten by stale lyrics',
    () async {
      final s = await setup();
      await s.repo.upsert(track('Song'));
      final client = StubLyrics(
        [found],
        beforeResponse: () => s.repo.upsert(
          const LibraryTrack(
            id: 'Song',
            relPath: 'Song.mp3',
            fileName: 'Song.mp3',
            title: 'New name',
            artist: 'Artist',
            artworkPath: 'cover.jpg',
          ),
        ),
      );
      await service(s.repo, s.docs, client, DateTime.now).enrichPending();
      final saved = (await s.repo.trackById('Song'))!;
      expect(saved.title, 'New name');
      expect(saved.lyrics, isNull);
    },
  );

  test(
    'legacy JSON lyrics are repaired without another network request',
    () async {
      final s = await setup();
      await s.repo.upsert(
        LibraryTrack(
          id: 'Song',
          relPath: 'Song.mp3',
          fileName: 'Song.mp3',
          title: 'Song',
          artist: 'Artist',
          artworkPath: 'cover.jpg',
          lyrics: jsonEncode({'lyrics': 'First line\nSecond line'}),
          lyricsSource: 'lyrics_ovh',
          enrichmentTried: true,
        ),
      );
      final client = StubLyrics([]);
      expect(
        await service(s.repo, s.docs, client, DateTime.now).enrichPending(),
        greaterThan(0),
      );
      expect(
        (await s.repo.trackById('Song'))!.lyrics,
        'First line\nSecond line',
      );
      expect(client.calls, 0);
    },
  );

  test('concurrent enrichment requests share one lookup', () async {
    final s = await setup();
    await s.repo.upsert(track('Song'));
    final client = StubLyrics([found]);
    final imports = service(s.repo, s.docs, client, DateTime.now);
    await Future.wait([imports.enrichPending(), imports.enrichPending()]);
    expect(client.calls, 1);
  });

  testWidgets('periodic lyric retries stop when library polling stops', (
    tester,
  ) async {
    final s = (await tester.runAsync(setup))!;
    final imports = CountingImports(s.repo, s.docs);
    final library = LibraryController(
      repository: s.repo,
      importService: imports,
    );
    addTearDown(library.dispose);
    library.startPolling(interval: const Duration(days: 1));
    await tester.pump(const Duration(minutes: 1));
    expect(imports.calls, 1);
    library.stopPolling();
    await tester.pump(const Duration(minutes: 1));
    expect(imports.calls, 1);
  });
}
