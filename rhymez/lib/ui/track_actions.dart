import 'package:flutter/material.dart';
import '../library/library_collections.dart';
import '../library/library_controller.dart';
import '../library/library_models.dart';
import '../player/player_controller.dart';
import 'artist_page.dart';
import 'edit_track_page.dart';

void openTrackArtist(
  BuildContext context,
  LibraryController library,
  PlayerController player,
  LibraryTrack track,
) {
  if (track.artistKey == null) return;
  final artist = library.artists.firstWhere(
    (item) => item.key == track.artistKey,
    orElse: () => ArtistSummary(
      key: track.artistKey!,
      name: track.displayArtist,
      trackCount: 0,
    ),
  );
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          ArtistPage(artist: artist, library: library, player: player),
    ),
  );
}

Future<MusicPlaylist?> createPlaylistDialog(
  BuildContext context,
  LibraryController library,
) async {
  final name = await showDialog<String>(
    context: context,
    builder: (_) => const _PlaylistNameDialog(),
  );
  if (name == null) return null;
  return library.createPlaylist(name);
}

class _PlaylistNameDialog extends StatefulWidget {
  const _PlaylistNameDialog();
  @override
  State<_PlaylistNameDialog> createState() => _PlaylistNameDialogState();
}

class _PlaylistNameDialogState extends State<_PlaylistNameDialog> {
  final _input = TextEditingController();
  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _input.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('New playlist'),
    content: TextField(
      controller: _input,
      autofocus: true,
      maxLength: 80,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(hintText: 'Playlist name'),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(onPressed: _submit, child: const Text('Create')),
    ],
  );
}

Future<void> choosePlaylist(
  BuildContext context,
  LibraryController library,
  LibraryTrack track,
) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Text(
              'Add to playlist',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          for (final playlist in library.collections.playlists)
            ListTile(
              leading: const Icon(Icons.queue_music),
              title: Text(playlist.name),
              subtitle: Text(
                '${library.playlistTracks(playlist).length} songs',
              ),
              onTap: () => Navigator.pop(sheetContext, playlist.id),
            ),
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text('New playlist'),
            onTap: () => Navigator.pop(sheetContext, 'new'),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted || choice == null) return;
  final playlist = choice == 'new'
      ? await createPlaylistDialog(context, library)
      : library.collections.playlists
            .where((item) => item.id == choice)
            .firstOrNull;
  if (playlist == null) return;
  await library.addToPlaylist(playlist, track);
  if (context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Added to ${playlist.name}')));
  }
}

/// Asks for a playlist: one that already exists, or a new one.
Future<MusicPlaylist?> chooseOrCreatePlaylist(
  BuildContext context,
  LibraryController library,
) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Text(
              'Add to playlist',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          for (final playlist in library.collections.playlists)
            ListTile(
              leading: const Icon(Icons.queue_music),
              title: Text(playlist.name),
              subtitle: Text(
                '${library.playlistTracks(playlist).length} songs',
              ),
              onTap: () => Navigator.pop(sheetContext, playlist.id),
            ),
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text('New playlist'),
            onTap: () => Navigator.pop(sheetContext, 'new'),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted || choice == null) return null;
  if (choice == 'new') return createPlaylistDialog(context, library);
  return library.collections.playlists
      .where((item) => item.id == choice)
      .firstOrNull;
}

/// Deletes a song: the file and the row, or only the row.
Future<void> deleteTrack(
  BuildContext context,
  LibraryController library,
  LibraryTrack track, {
  bool deleteFile = true,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(deleteFile ? 'Delete this song?' : 'Remove from library?'),
      content: Text(
        deleteFile
            ? 'The file is deleted from this phone as well. This cannot be undone.'
            : 'The song leaves your library, but the file stays on the phone.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(deleteFile ? 'Delete' : 'Remove'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  await library.deleteTrack(track, deleteFile: deleteFile);
}

Future<void> showTrackActions(
  BuildContext context,
  LibraryController library,
  PlayerController player,
  LibraryTrack track, {
  MusicPlaylist? playlist,
}) async {
  final action = await showModalBottomSheet<String>(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            title: Text(
              track.displayTitle,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(track.displayArtist),
          ),
          ListTile(
            leading: Icon(
              library.isFavorite(track)
                  ? Icons.favorite
                  : Icons.favorite_border,
            ),
            title: Text(
              library.isFavorite(track)
                  ? 'Remove from favorites'
                  : 'Add to favorites',
            ),
            onTap: () => Navigator.pop(sheetContext, 'favorite'),
          ),
          ListTile(
            leading: const Icon(Icons.playlist_add),
            title: const Text('Add to playlist'),
            onTap: () => Navigator.pop(sheetContext, 'playlist'),
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Edit details'),
            subtitle: const Text('Name, artist, album and cover'),
            onTap: () => Navigator.pop(sheetContext, 'edit'),
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: const Text('Delete song'),
            subtitle: const Text('The file goes with it'),
            onTap: () => Navigator.pop(sheetContext, 'delete'),
          ),
          ListTile(
            leading: const Icon(Icons.playlist_remove),
            title: const Text('Remove from library'),
            subtitle: const Text('The file stays on the phone'),
            onTap: () => Navigator.pop(sheetContext, 'removeFromLibrary'),
          ),
          if (playlist != null)
            ListTile(
              leading: const Icon(Icons.playlist_remove),
              title: const Text('Remove from this playlist'),
              onTap: () => Navigator.pop(sheetContext, 'remove'),
            ),
          if (track.artistKey != null)
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('Go to artist'),
              onTap: () => Navigator.pop(sheetContext, 'artist'),
            ),
          const SizedBox(height: 12),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  switch (action) {
    case 'favorite':
      await library.toggleFavorite(track);
    case 'playlist':
      await choosePlaylist(context, library, track);
    case 'remove':
      await library.removeFromPlaylist(playlist!, track);
    case 'artist':
      openTrackArtist(context, library, player, track);
    case 'edit':
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => EditTrackPage(library: library, track: track),
        ),
      );
    case 'delete':
      await deleteTrack(context, library, track);
    case 'removeFromLibrary':
      await deleteTrack(context, library, track, deleteFile: false);
  }
}
