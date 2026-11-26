import 'package:flutter/material.dart';
import '../library/library_controller.dart';
import '../library/library_models.dart';
import '../player/player_controller.dart';
import 'album_page.dart';
import 'artist_page.dart';
import 'artwork_image.dart';
import 'collection_page.dart';
import 'rhymez_theme.dart';
import 'track_actions.dart';
import 'track_tile.dart';

enum _Sort { title, artist, recent }

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, required this.library, required this.player});
  final LibraryController library;
  final PlayerController player;
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final _search = TextEditingController();
  int _section = 0;
  _Sort _sort = _Sort.title;
  bool _favoritesOnly = false;

  /// The songs that are chosen, while several are being chosen.
  final Set<String> _selected = {};

  bool get _selectionMode => _selected.isNotEmpty;

  void _toggleSelection(LibraryTrack track) {
    setState(() {
      if (!_selected.remove(track.id)) _selected.add(track.id);
    });
  }

  void _clearSelection() => setState(_selected.clear);

  List<LibraryTrack> get _selectedTracks => widget.library.tracks
      .where((track) => _selected.contains(track.id))
      .toList();

  Future<void> _deleteSelected() async {
    final tracks = _selectedTracks;
    if (tracks.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete ${tracks.length} songs?'),
        content: const Text(
          'The files are deleted from this phone as well. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    for (final track in tracks) {
      await widget.library.deleteTrack(track);
    }
    _clearSelection();
  }

  Future<void> _addSelectedToPlaylist() async {
    final tracks = _selectedTracks;
    if (tracks.isEmpty) return;
    final playlist = await chooseOrCreatePlaylist(context, widget.library);
    if (playlist == null) return;
    for (final track in tracks) {
      await widget.library.addToPlaylist(playlist, track);
    }
    _clearSelection();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Added ${tracks.length} songs to ${playlist.name}')),
    );
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<LibraryTrack> get _tracks {
    final query = _search.text.trim().toLowerCase();
    final tracks = widget.library.tracks.where((track) {
      if (_favoritesOnly && !widget.library.isFavorite(track)) return false;
      return query.isEmpty ||
          [
            track.displayTitle,
            track.displayArtist,
            track.displayAlbum,
            track.fileName,
          ].any((value) => value.toLowerCase().contains(query));
    }).toList();
    tracks.sort(
      (a, b) => switch (_sort) {
        _Sort.title => a.displayTitle.toLowerCase().compareTo(
          b.displayTitle.toLowerCase(),
        ),
        _Sort.artist => a.displayArtist.toLowerCase().compareTo(
          b.displayArtist.toLowerCase(),
        ),
        _Sort.recent => b.addedAt.compareTo(a.addedAt),
      },
    );
    return tracks;
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([widget.library, widget.player]),
    builder: (context, _) => SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 16, 0),
            child: Column(
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.graphic_eq_rounded,
                      color: RhymezTheme.pink,
                      size: 23,
                    ),
                    SizedBox(width: 7),
                    Text(
                      'RHYMEZ',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.8,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Library',
                  style: TextStyle(
                    fontSize: 38,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.2,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  key: const Key('library-search'),
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Songs, artists, albums',
                    prefixIcon: const Icon(
                      Icons.search,
                      color: RhymezTheme.muted,
                    ),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(_search.clear),
                          ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    for (final (index, label) in [
                      'Songs',
                      'Albums',
                      'Artists',
                      'Playlists',
                    ].indexed)
                      Expanded(
                        child: InkWell(
                          onTap: () => setState(() => _section = index),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 48),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: _section == index
                                      ? RhymezTheme.pink
                                      : Colors.transparent,
                                  width: 2,
                                ),
                              ),
                            ),
                            child: Text(
                              label,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: _section == index
                                    ? RhymezTheme.pink
                                    : RhymezTheme.muted,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (widget.library.busy) const LinearProgressIndicator(minHeight: 2),
          if (widget.library.message != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  widget.library.message!,
                  style: const TextStyle(
                    color: RhymezTheme.muted,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          Expanded(
            child: widget.library.loading
                ? const Center(child: CircularProgressIndicator())
                : _content(context),
          ),
        ],
      ),
    ),
  );

  Widget _content(BuildContext context) {
    if (widget.library.tracks.isEmpty && _section != 3) {
      return ListView(
        children: [
          const SizedBox(height: 64),
          const Icon(
            Icons.library_music_outlined,
            size: 56,
            color: RhymezTheme.pink,
          ),
          const SizedBox(height: 20),
          const Center(
            child: Text(
              'Your music lives here',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(40, 12, 40, 24),
            child: Text(
              'Drop your music into On My iPhone / Rhymez in Files and it shows up here. Artwork and lyrics are found automatically.',
              textAlign: TextAlign.center,
              style: TextStyle(color: RhymezTheme.muted, height: 1.6),
            ),
          ),
          Center(
            child: FilledButton.icon(
              onPressed: () => widget.library.scanDocuments(),
              icon: const Icon(Icons.refresh),
              label: const Text('Look for music'),
            ),
          ),
        ],
      );
    }
    return switch (_section) {
      0 => _songs(context),
      1 => _albums(context),
      2 => _artists(context),
      _ => _playlists(context),
    };
  }

  Widget _songs(BuildContext context) {
    final tracks = _tracks;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          child: Row(
            children: [
              if (_selectionMode)
                TextButton.icon(
                  onPressed: _clearSelection,
                  icon: const Icon(Icons.close, size: 20),
                  label: Text('${_selected.length} chosen'),
                  style: TextButton.styleFrom(
                    foregroundColor: RhymezTheme.pink,
                  ),
                )
              else
                TextButton.icon(
                  onPressed: () =>
                      setState(() => _favoritesOnly = !_favoritesOnly),
                  icon: Icon(
                    _favoritesOnly ? Icons.favorite : Icons.favorite_border,
                    size: 20,
                  ),
                  label: const Text('Favorites'),
                  style: TextButton.styleFrom(
                    foregroundColor: _favoritesOnly
                        ? RhymezTheme.pink
                        : Colors.white,
                  ),
                ),
              const Spacer(),
              PopupMenuButton<_Sort>(
                tooltip: 'Sort songs',
                initialValue: _sort,
                onSelected: (sort) => setState(() => _sort = sort),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: _Sort.title, child: Text('Title')),
                  PopupMenuItem(value: _Sort.artist, child: Text('Artist')),
                  PopupMenuItem(
                    value: _Sort.recent,
                    child: Text('Recently added'),
                  ),
                ],
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Text(
                        switch (_sort) {
                          _Sort.title => 'Title',
                          _Sort.artist => 'Artist',
                          _Sort.recent => 'Recent',
                        },
                        style: const TextStyle(
                          fontSize: 13,
                          color: RhymezTheme.muted,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.sort,
                        size: 20,
                        color: RhymezTheme.muted,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: tracks.isEmpty
              ? _empty(
                  _favoritesOnly ? 'No favorites yet' : 'No songs found',
                  _favoritesOnly
                      ? 'Add a heart from the song options menu.'
                      : 'Try a different title, artist or album.',
                )
              : RefreshIndicator(
                  onRefresh: widget.library.load,
                  child: ListView.builder(
                    key: const PageStorageKey('library-songs'),
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: tracks.length + 1,
                    itemBuilder: (context, index) {
                      if (index == tracks.length) {
                        return Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            '${tracks.length} songs in your library',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12,
                              color: RhymezTheme.muted,
                            ),
                          ),
                        );
                      }
                      final track = tracks[index];
                      return TrackTile(
                        track: track,
                        artworkPath: widget.library.resolve(track.artworkPath),
                        isPlaying: widget.player.current?.id == track.id,
                        selectionMode: _selectionMode,
                        selected: _selected.contains(track.id),
                        onTap: () {
                          if (_selectionMode) {
                            _toggleSelection(track);
                            return;
                          }
                          widget.player.playQueue(
                            tracks,
                            index,
                            documentsPath: widget.library.documentsPath,
                          );
                        },
                        onLongPress: () => _toggleSelection(track),
                        onArtistTap: track.artistKey == null
                            ? null
                            : () => openTrackArtist(
                                context,
                                widget.library,
                                widget.player,
                                track,
                              ),
                        onMore: _selectionMode
                            ? null
                            : () => showTrackActions(
                                context,
                                widget.library,
                                widget.player,
                                track,
                              ),
                      );
                    },
                  ),
                ),
        ),
        if (_selectionMode) _selectionBar(),
      ],
    );
  }

  /// The bar of things to do with the chosen songs.
  Widget _selectionBar() => Container(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      border: Border(
        top: BorderSide(
          color: Theme.of(context).dividerColor.withValues(alpha: 0.3),
        ),
      ),
    ),
    child: Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _addSelectedToPlaylist,
            icon: const Icon(Icons.playlist_add),
            label: const Text('Playlist'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.icon(
            onPressed: _deleteSelected,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete'),
            style: FilledButton.styleFrom(
              backgroundColor: RhymezTheme.pink,
              foregroundColor: Colors.white,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _albums(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final albums = widget.library.albums
        .where(
          (album) =>
              query.isEmpty ||
              ('${album.name} ${album.artist ?? ''}').toLowerCase().contains(
                query,
              ),
        )
        .toList();
    if (albums.isEmpty) {
      return _empty('No albums found', 'Imported album tags appear here.');
    }
    return GridView.builder(
      padding: const EdgeInsets.all(22),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 240,
        mainAxisSpacing: 22,
        crossAxisSpacing: 18,
        childAspectRatio: 0.72,
      ),
      itemCount: albums.length,
      itemBuilder: (context, index) {
        final album = albums[index];
        final artTrack = widget.library.tracks
            .where(
              (track) =>
                  track.displayAlbum.toLowerCase() ==
                      album.name.toLowerCase() &&
                  track.hasArtwork,
            )
            .firstOrNull;
        return InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => AlbumPage(
                album: album,
                library: widget.library,
                player: widget.player,
              ),
            ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ArtworkImage(
                  path: widget.library.resolve(artTrack?.artworkPath),
                  size: constraints.maxWidth,
                  radius: 12,
                ),
                const SizedBox(height: 10),
                Text(
                  album.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 3),
                Text(
                  album.artist ?? 'Unknown Artist',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: RhymezTheme.muted,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _artists(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final artists = widget.library.artists
        .where(
          (artist) =>
              query.isEmpty || artist.name.toLowerCase().contains(query),
        )
        .toList();
    if (artists.isEmpty) return _empty('No artists found', 'Try another name.');
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 12),
      itemCount: artists.length,
      itemBuilder: (context, index) {
        final artist = artists[index];
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 22,
            vertical: 8,
          ),
          leading: const CircleAvatar(
            backgroundColor: RhymezTheme.surface,
            child: Icon(Icons.person_outline, color: RhymezTheme.pink),
          ),
          title: Text(
            artist.name,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            '${artist.trackCount} songs',
            style: const TextStyle(color: RhymezTheme.muted),
          ),
          trailing: const Icon(Icons.chevron_right, color: RhymezTheme.muted),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ArtistPage(
                artist: artist,
                library: widget.library,
                player: widget.player,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _playlists(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final playlists = widget.library.collections.playlists
        .where(
          (playlist) =>
              query.isEmpty || playlist.name.toLowerCase().contains(query),
        )
        .toList();
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 10),
      children: [
        ListTile(
          leading: const Icon(Icons.add, color: RhymezTheme.pink),
          title: const Text('New playlist'),
          onTap: () => createPlaylistDialog(context, widget.library),
        ),
        ListTile(
          leading: const Icon(Icons.favorite, color: RhymezTheme.pink),
          title: const Text('Favorites'),
          subtitle: Text(
            '${widget.library.tracks
                    .where(widget.library.isFavorite)
                    .length} songs',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => CollectionPage(
                library: widget.library,
                player: widget.player,
              ),
            ),
          ),
        ),
        for (final playlist in playlists)
          ListTile(
            leading: const Icon(Icons.queue_music, color: RhymezTheme.muted),
            title: Text(playlist.name),
            subtitle: Text(
              '${widget.library.playlistTracks(playlist).length} songs',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => CollectionPage(
                  library: widget.library,
                  player: widget.player,
                  playlist: playlist,
                ),
              ),
            ),
          ),
        if (playlists.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Text(
              'Make a playlist for whatever you are in the mood for.',
              textAlign: TextAlign.center,
              style: TextStyle(color: RhymezTheme.muted, height: 1.5),
            ),
          ),
      ],
    );
  }

  Widget _empty(String title, String detail) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          Text(
            detail,
            textAlign: TextAlign.center,
            style: const TextStyle(color: RhymezTheme.muted),
          ),
        ],
      ),
    ),
  );
}
