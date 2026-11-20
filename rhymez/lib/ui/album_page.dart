/// One album and its songs.
library;

import 'package:flutter/material.dart';

import '../library/library_controller.dart';
import '../library/library_models.dart';
import '../player/player_controller.dart';
import 'track_tile.dart';

class AlbumPage extends StatefulWidget {
  const AlbumPage({
    super.key,
    required this.album,
    required this.library,
    required this.player,
  });

  final AlbumSummary album;
  final LibraryController library;
  final PlayerController player;

  @override
  State<AlbumPage> createState() => _AlbumPageState();
}

class _AlbumPageState extends State<AlbumPage> {
  late Future<List<LibraryTrack>> _tracks;

  @override
  void initState() {
    super.initState();
    _tracks = widget.library.tracksByAlbum(widget.album.name);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.album.name)),
      body: FutureBuilder<List<LibraryTrack>>(
        future: _tracks,
        builder: (context, snapshot) {
          final tracks = snapshot.data ?? const <LibraryTrack>[];
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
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
