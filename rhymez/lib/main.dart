/// Rhymez — a personal music player.
///
/// The app owns its library: files are copied into its own storage, indexed in
/// SQLite, and enriched with artwork and lyrics on the way in.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path_provider/path_provider.dart';

import 'library/import_service.dart';
import 'library/library_controller.dart';
import 'library/library_database.dart';
import 'library/library_repository.dart';
import 'library/tag_reader.dart';
import 'player/player_controller.dart';
import 'ui/home_shell.dart';
import 'ui/rhymez_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.alaa.rhymez.audio',
    androidNotificationChannelName: 'Rhymez playback',
    androidNotificationOngoing: true,
  );

  final database = await LibraryDatabase.open();
  final repository = LibraryRepository(database);
  final documents = await getApplicationDocumentsDirectory();
  final importService = ImportService(
    repository: repository,
    tagReader: TagReader(),
    documentsDirectory: documents,
  );
  final library = LibraryController(
    repository: repository,
    importService: importService,
  );
  final player = PlayerController();
  player.onTrackStarted = (track) => repository.markPlayed(track.id);
  player.onDurationKnown = (track, duration) async {
    await repository.updateDuration(track.id, duration.inMilliseconds);
    await library.load();
  };

  await library.load();
  library.startPolling();
  unawaited(library.enrichMissing());
  unawaited(library.fillMissingDurations());

  runApp(RhymezApp(library: library, player: player));
}

class RhymezApp extends StatelessWidget {
  const RhymezApp({super.key, required this.library, required this.player});

  final LibraryController library;
  final PlayerController player;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rhymez',
      debugShowCheckedModeBanner: false,
      theme: RhymezTheme.dark,
      home: HomeShell(library: library, player: player),
    );
  }
}
