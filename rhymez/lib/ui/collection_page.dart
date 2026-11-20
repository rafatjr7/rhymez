import 'package:flutter/material.dart';
import '../library/library_collections.dart';
import '../library/library_controller.dart';
import '../player/player_controller.dart';
import 'track_actions.dart';
import 'track_tile.dart';

class CollectionPage extends StatelessWidget {
  const CollectionPage({
    super.key,
    required this.library,
    required this.player,
    this.playlist,
  });
  final LibraryController library;
  final PlayerController player;
  final MusicPlaylist? playlist;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([library, player]),
    builder: (context, _) {
      final tracks = playlist == null
          ? library.tracks.where(library.isFavorite).toList()
          : library.playlistTracks(playlist!);
      return Scaffold(
        appBar: AppBar(
          title: Text(playlist?.name ?? 'Favorites'),
          actions: [
            if (playlist != null)
              IconButton(
                tooltip: 'Delete playlist',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (dialogContext) => AlertDialog(
                      title: const Text('Delete playlist?'),
                      content: const Text(
                        'Your songs will stay in the library.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialogContext, false),
                          child: const Text('Cancel'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(dialogContext, true),
                          child: const Text('Delete'),
                        ),
                      ],
                    ),
                  );
                  if (confirm != true) return;
                  await library.deletePlaylist(playlist!);
                  if (context.mounted) Navigator.pop(context);
                },
              ),
          ],
        ),
        body: tracks.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Text(
                    'Add songs here from the song options menu.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : ListView.builder(
                itemCount: tracks.length,
                itemBuilder: (context, index) {
                  final track = tracks[index];
                  return TrackTile(
                    track: track,
                    artworkPath: library.resolve(track.artworkPath),
                    isPlaying: player.current?.id == track.id,
                    onTap: () => player.playQueue(
                      tracks,
                      index,
                      documentsPath: library.documentsPath,
                    ),
                    onMore: () => showTrackActions(
                      context,
                      library,
                      player,
                      track,
                      playlist: playlist,
                    ),
                  );
                },
              ),
      );
    },
  );
}
