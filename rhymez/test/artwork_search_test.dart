import 'package:alaa_core/alaa_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhymez/library/import_service.dart';
import 'package:rhymez/library/library_controller.dart';
import 'package:rhymez/library/tag_reader.dart';
import 'package:rhymez/ui/edit_track_page.dart';

import 'widget_test.dart' as fixtures;

class SearchClient extends ArtworkClient {
  SearchClient(this.outcome, {this.throws = false});
  final ArtworkSearchOutcome outcome;
  final bool throws;
  String? artist;
  String? title;
  String? album;
  int calls = 0;

  @override
  Future<ArtworkSearchOutcome> search({
    required String artist,
    required String title,
    String? album,
    String country = 'US',
  }) async {
    calls++;
    this.artist = artist;
    this.title = title;
    this.album = album;
    if (throws) throw StateError('unavailable');
    return outcome;
  }
}

Future<void> openEditor(WidgetTester tester, SearchClient client) async {
  final fixture = await fixtures.buildLibrary(tester);
  final library = LibraryController(
    repository: fixture.repository,
    importService: ImportService(
      repository: fixture.repository,
      tagReader: TagReader(),
      documentsDirectory: fixture.importService.documentsDirectory,
      artworkClient: client,
    ),
  );
  addTearDown(library.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: EditTrackPage(library: library, track: fixture.tracks.first),
    ),
  );
}

void main() {
  testWidgets('empty artwork search explains how to try another query', (
    tester,
  ) async {
    await openEditor(tester, SearchClient(const ArtworkSearchOutcome()));
    await tester.tap(find.text('Search online'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No covers found.'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('connection errors are visible and allow another attempt', (
    tester,
  ) async {
    final client = SearchClient(
      const ArtworkSearchOutcome(failure: ArtworkSearchFailure.connection),
    );
    await openEditor(tester, client);
    await tester.tap(find.text('Search online'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not connect.'), findsOneWidget);
    await tester.tap(find.text('Search online'));
    await tester.pumpAndSettle();
    expect(client.calls, 2);
  });

  testWidgets('search uses edited metadata and displays returned covers', (
    tester,
  ) async {
    final client = SearchClient(
      const ArtworkSearchOutcome(
        results: [
          ArtworkResult(
            artworkUrl: 'https://example.com/cover.jpg',
            trackName: 'New song',
          ),
        ],
      ),
    );
    await openEditor(tester, client);
    await tester.enterText(find.byType(TextField).at(0), 'New song');
    await tester.enterText(find.byType(TextField).at(1), 'New artist');
    await tester.enterText(find.byType(TextField).at(2), 'New album');
    await tester.ensureVisible(find.text('Search online'));
    await tester.tap(find.text('Search online'));
    await tester.pumpAndSettle();
    expect(client.title, 'New song');
    expect(client.artist, 'New artist');
    expect(client.album, 'New album');
    expect(find.text('Found online'), findsOneWidget);
  });

  testWidgets('unexpected failure stops the spinner and displays feedback', (
    tester,
  ) async {
    await openEditor(
      tester,
      SearchClient(const ArtworkSearchOutcome(), throws: true),
    );
    await tester.tap(find.text('Search online'));
    await tester.pumpAndSettle();
    expect(find.text('Could not search. Please try again.'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
