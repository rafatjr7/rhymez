import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:rhymez/library/library_controller.dart';
import 'package:rhymez/library/library_database.dart';
import 'package:rhymez/library/library_models.dart';
import 'package:rhymez/main.dart';
import 'package:rhymez/player/player_controller.dart';
import 'package:rhymez/ui/now_playing_page.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'widget_test.dart' as fixtures;

class PreviewPlayer extends PlayerController {
  List<LibraryTrack> tracks = [];
  @override
  List<LibraryTrack> get queue => List.unmodifiable(tracks);
  @override
  int get currentIndex => tracks.indexWhere((track) => track.id == current?.id);
  @override
  Future<void> playQueue(
    List<LibraryTrack> value,
    int index, {
    required String documentsPath,
  }) async {
    tracks = List.of(value);
    current = value[index];
    playing = true;
    duration = current!.duration ?? const Duration(minutes: 4);
    notifyListeners();
  }

  @override
  Future<void> toggle() async {
    playing = !playing;
    notifyListeners();
  }

  @override
  Future<void> toggleShuffle() async {
    shuffleEnabled = !shuffleEnabled;
    notifyListeners();
  }

  @override
  Future<void> cycleRepeat() async {
    repeatMode = repeatMode == LoopMode.off ? LoopMode.all : LoopMode.off;
    notifyListeners();
  }

  @override
  Future<void> seek(Duration value) async {
    position = value;
    notifyListeners();
  }
}

void main() {
  testWidgets('a song can be added to a new playlist through the UI', (
    tester,
  ) async {
    final library = await fixtures.buildLibrary(tester);
    final player = PreviewPlayer();
    addTearDown(player.dispose);
    await tester.pumpWidget(RhymezApp(library: library, player: player));
    await tester.tap(find.byTooltip('Song options').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to playlist'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New playlist'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Evening mix');
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(library.collections.playlists.single.name, 'Evening mix');
    expect(
      library
          .playlistTracks(library.collections.playlists.single)
          .single
          .displayTitle,
      'Other Song',
    );
    await tester.tap(find.text('Playlists'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Evening mix'));
    await tester.pumpAndSettle();
    expect(find.text('Other Song'), findsOneWidget);
    expect(find.text('Ya Salem'), findsNothing);
  });
  testWidgets('mini-player stays available on artist pages', (tester) async {
    final library = await fixtures.buildLibrary(tester);
    final player = PreviewPlayer();
    addTearDown(player.dispose);
    await player.playQueue(
      library.tracks,
      0,
      documentsPath: library.documentsPath,
    );
    await tester.pumpWidget(RhymezApp(library: library, player: player));
    await tester.tap(find.text('Artists'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Motive'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mini-player')), findsOneWidget);
    await tester.tap(find.byKey(const Key('mini-player')));
    await tester.pumpAndSettle();
    expect(find.text('NOW PLAYING'), findsOneWidget);
  });
  testWidgets('library search filters locally by title and can be cleared', (
    tester,
  ) async {
    final library = await fixtures.buildLibrary(tester);
    final player = PreviewPlayer();
    addTearDown(player.dispose);
    await tester.pumpWidget(RhymezApp(library: library, player: player));
    await tester.enterText(find.byKey(const Key('library-search')), 'salem');
    await tester.pump();
    expect(find.text('Ya Salem'), findsOneWidget);
    expect(find.text('Ya Hlel'), findsNothing);
    await tester.tap(find.byTooltip('Clear search').first);
    await tester.pump();
    expect(find.text('Ya Hlel'), findsOneWidget);
  });

  testWidgets('Imports explains the folder drop, never the playing screen', (
    tester,
  ) async {
    final library = await fixtures.buildLibrary(tester);
    final player = PreviewPlayer();
    addTearDown(player.dispose);
    await tester.pumpWidget(RhymezApp(library: library, player: player));
    await tester.tap(find.text('Imports'));
    await tester.pumpAndSettle();
    expect(find.text('Drop files into Rhymez'), findsOneWidget);
    expect(find.text('Import from Files'), findsNothing);
    expect(find.text('From a YouTube link'), findsNothing);
    expect(find.byType(NowPlayingPage), findsNothing);
  });

  testWidgets('mini-player opens full player and returns to the previous tab', (
    tester,
  ) async {
    final library = await fixtures.buildLibrary(tester);
    final player = PreviewPlayer();
    addTearDown(player.dispose);
    await player.playQueue(
      library.tracks,
      0,
      documentsPath: library.documentsPath,
    );
    await tester.pumpWidget(RhymezApp(library: library, player: player));
    await tester.tap(find.text('Search').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mini-player')));
    await tester.pumpAndSettle();
    expect(find.text('NOW PLAYING'), findsOneWidget);
    await tester.tap(find.byTooltip('Close player'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('global-search')), findsOneWidget);
  });

  testWidgets(
    'favorite and playlist memberships survive controller reload and metadata replacement',
    (tester) async {
      final library = await fixtures.buildLibrary(tester);
      final track = library.tracks.first;
      await library.toggleFavorite(track);
      final playlist = await library.createPlaylist('Late nights');
      await library.addToPlaylist(playlist, track);
      await library.addToPlaylist(playlist, track);
      expect(library.playlistTracks(playlist).length, 1);
      await library.repository.upsert(
        track.copyWith(lyrics: 'Enriched lyrics'),
      );

      final restored = LibraryController(
        repository: library.repository,
        importService: library.importService,
      );
      addTearDown(restored.dispose);
      await restored.load();
      expect(restored.isFavorite(track), isTrue);
      expect(
        restored
            .playlistTracks(restored.collections.playlists.single)
            .single
            .id,
        track.id,
      );
      await restored.removeFromPlaylist(
        restored.collections.playlists.single,
        track,
      );
      final stored =
          jsonDecode((await library.repository.readPreference('collections'))!)
              as Map;
      expect((stored['playlists'] as List).first['tracks'], isEmpty);
    },
  );

  testWidgets('player controls and timer update visible state', (tester) async {
    final library = await fixtures.buildLibrary(tester);
    final player = PreviewPlayer();
    addTearDown(player.dispose);
    await player.playQueue(
      library.tracks,
      0,
      documentsPath: library.documentsPath,
    );
    await tester.pumpWidget(RhymezApp(library: library, player: player));
    await tester.tap(find.byKey(const Key('mini-player')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Shuffle off'));
    await tester.tap(find.byTooltip('Shuffle off'));
    await tester.pump();
    expect(player.shuffleEnabled, isTrue);
    await tester.ensureVisible(find.text('Sleep timer'));
    await tester.tap(find.text('Sleep timer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15 minutes'));
    await tester.pumpAndSettle();
    expect(player.sleepRemaining!.inMinutes, inInclusiveRange(14, 15));
    player.setSleepTimer(null);
    expect(player.sleepRemaining, isNull);
  });

  testWidgets('full lyrics retain lines after the original eight-line cutoff', (
    tester,
  ) async {
    final player = PreviewPlayer();
    addTearDown(player.dispose);
    final track = LibraryTrack(
      id: 'lyrics',
      relPath: 'song.mp3',
      fileName: 'song.mp3',
      lyrics: List.generate(20, (index) => 'Lyric line $index').join('\n'),
    );
    player.current = track;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LyricsPanel(track: track, player: player),
        ),
      ),
    );
    expect(find.textContaining('Lyric line 19'), findsOneWidget);
  });

  test(
    'schema upgrade preserves existing songs and adds collections storage',
    () async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfiNoIsolate;
      final temp = await Directory.systemTemp.createTemp('rhymez-migration-');
      final path = '${temp.path}${Platform.pathSeparator}library.db';
      final old = await openDatabase(
        path,
        version: 2,
        onCreate: (db, _) async {
          await LibraryDatabase.createSchema(db);
          await db.execute('DROP TABLE library_preference');
          await db.insert('track', {
            'id': 'keep',
            'relPath': 'keep.mp3',
            'fileName': 'keep.mp3',
          });
        },
      );
      await old.close();
      final upgraded = await LibraryDatabase.open(path: path);
      expect((await upgraded.db.query('track')).single['id'], 'keep');
      expect(await upgraded.db.query('library_preference'), isEmpty);
      await upgraded.close();
      await deleteDatabase(path);
      await temp.delete();
    },
  );
}
