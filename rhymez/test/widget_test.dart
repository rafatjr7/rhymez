import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhymez/library/import_service.dart';
import 'package:rhymez/library/library_controller.dart';
import 'package:rhymez/library/library_database.dart';
import 'package:rhymez/library/library_models.dart';
import 'package:rhymez/library/library_repository.dart';
import 'package:rhymez/library/tag_reader.dart';
import 'package:rhymez/main.dart';
import 'package:rhymez/player/player_controller.dart';
import 'test_database.dart';

/// A library with three songs in it.
///
/// The index lives on disk, and a widget test runs in a world where the
/// clock is held still — so the work that touches the disk is done with
/// [WidgetTester.runAsync], which lets the real database answer.
///
/// The controller itself is made out here, in the test's own world: the work
/// it starts later — saving a playlist, for one — then runs in the same
/// world, and the test can wait for it.
Future<LibraryController> buildLibrary(
  WidgetTester tester, {
  Directory? documentsDirectory,
}) async {
  final db = (await tester.runAsync(() async {
    final opened = await openTestDatabase();
    await LibraryDatabase.createSchema(opened);
    return opened;
  }))!;

  final repository = LibraryRepository(LibraryDatabase(db));
  final importService = ImportService(
    repository: repository,
    tagReader: TagReader(),
    documentsDirectory: documentsDirectory ?? Directory.systemTemp,
  );
  final controller = LibraryController(
    repository: repository,
    importService: importService,
  );
  addTearDown(controller.dispose);

  await tester.runAsync(() async {
    await repository.upsert(
      LibraryTrack(
        id: '1',
        relPath: '01 Ya Salem.mp3',
        fileName: '01 Ya Salem.mp3',
        title: 'Ya Salem',
        artist: 'Motive',
        artistKey: 'motive',
        album: 'Ahl Calam',
        trackNo: 1,
      ),
    );
    await repository.upsert(
      LibraryTrack(
        id: '2',
        relPath: '02 Ya Hlel.mp3',
        fileName: '02 Ya Hlel.mp3',
        title: 'Ya Hlel',
        artist: 'Motive',
        artistKey: 'motive',
        album: 'Ahl Calam',
        trackNo: 2,
      ),
    );
    await repository.upsert(
      LibraryTrack(
        id: '3',
        relPath: 'Other.mp3',
        fileName: 'Other.mp3',
        title: 'Other Song',
        artist: 'Marwan Pablo',
        artistKey: 'marwan pablo',
        album: 'Other Album',
      ),
    );

    await controller.load();
  });

  return controller;
}

void main() {
  testWidgets('shows the library', (WidgetTester tester) async {
    final library = await buildLibrary(tester);
    await tester.pumpWidget(
      RhymezApp(library: library, player: PlayerController()),
    );

    expect(find.byIcon(Icons.library_music), findsOneWidget);
    expect(find.text('Ya Salem'), findsOneWidget);
    expect(find.text('Ya Hlel'), findsOneWidget);
    expect(find.text('Other Song'), findsOneWidget);
  });

  testWidgets('groups tracks under one artist page', (
    WidgetTester tester,
  ) async {
    final library = await buildLibrary(tester);
    await tester.pumpWidget(
      RhymezApp(library: library, player: PlayerController()),
    );

    await tester.tap(find.text('Artists'));
    await tester.pumpAndSettle();

    expect(find.text('Motive'), findsOneWidget);
    expect(find.text('2 songs'), findsOneWidget);
  });

  testWidgets('tapping an artist name shows only their songs', (
    WidgetTester tester,
  ) async {
    final library = await buildLibrary(tester);
    await tester.pumpWidget(
      RhymezApp(library: library, player: PlayerController()),
    );

    // The artist name on a song row is tappable.
    await tester.tap(find.text('Motive').first);
    await tester.pumpAndSettle();

    expect(find.text('Ya Salem'), findsOneWidget);
    expect(find.text('Ya Hlel'), findsOneWidget);
    expect(find.text('Other Song'), findsNothing);
  });
}

