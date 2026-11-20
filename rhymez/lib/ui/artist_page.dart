/// One artist, and every downloaded song of theirs.
///
/// This is the page you land on when you tap an artist's name anywhere in the
/// app: a song row, the now-playing screen, the search results.
library;

import 'package:flutter/material.dart';

import '../library/library_controller.dart';
import '../library/library_models.dart';
import '../player/player_controller.dart';
import 'track_tile.dart';

class ArtistPage extends StatefulWidget {
  const ArtistPage({
    super.key,
    required this.artist,
    required this.library,
    required this.player,
  });

  final ArtistSummary artist;
  final LibraryController library;
  final PlayerController player;

  @override
  State<ArtistPage> createState() => _ArtistPageState();
}

class _ArtistPageState extends State<ArtistPage> {
  late Future<List<LibraryTrack>> _tracks;

  @override
  void initState() {
    super.initState();
    _tracks = widget.library.tracksByArtist(widget.artist.key);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.artist.name)),
      body: FutureBuilder<List<LibraryTrack>>(
        future: _tracks,
        builder: (context, snapshot) {
          final tracks = snapshot.data ?? const <LibraryTrack>[];
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (tracks.isEmpty) {
            return const Center(child: Text('No songs by this artist yet'));
          }
          return ListView.builder(
            itemCount: tracks.length,
            itemBuilder: (context, index) {
              final track = tracks[index];
              return TrackTile(
                track: track,
                artworkPath: widget.library.resolve(track.artworkPath),
                onTap: () => widget.player.playQueue(
                  tracks,
                  index,
                  documentsPath: widget.library.documentsPath,
                ),
              );
            },
          );
        },
      ),
    );
  }
}
