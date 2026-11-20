/// The library screen: songs, artists and albums.
library;

import 'package:flutter/material.dart';

import '../library/library_controller.dart';
import '../library/library_models.dart';
import '../player/player_controller.dart';
import 'album_page.dart';
import 'artist_page.dart';
import 'track_tile.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({
    super.key,
    required this.library,
    required this.player,
  });

  final LibraryController library;
  final PlayerController player;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Library'),
        actions: [
          IconButton(
            tooltip: 'Import files',
            onPressed: widget.library.busy
                ? null
                : () => widget.library.importFromPicker(),
            icon: widget.library.busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.add),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Songs'),
            Tab(text: 'Artists'),
            Tab(text: 'Albums'),
          ],
        ),
      ),
      body: AnimatedBuilder(
        animation: widget.library,
        builder: (context, _) {
          if (widget.library.loading) {
            return const Center(child: CircularProgressIndicator());
          }
          return TabBarView(
            controller: _tabs,
            children: [
              _SongsTab(library: widget.library, player: widget.player),
              _ArtistsTab(library: widget.library, player: widget.player),
              _AlbumsTab(library: widget.library, player: widget.player),
            ],
          );
        },
      ),
    );
  }
}

class _SongsTab extends StatelessWidget {
  const _SongsTab({required this.library, required this.player});

  final LibraryController library;
  final PlayerController player;

  @override
  Widget build(BuildContext context) {
    final tracks = library.tracks;
    if (tracks.isEmpty) {
      return _EmptyLibrary(library: library);
    }
    return RefreshIndicator(
      onRefresh: library.load,
      child: ListView.builder(
        itemCount: tracks.length,
        itemBuilder: (context, index) {
          final track = tracks[index];
          return TrackTile(
            track: track,
            artworkPath: library.resolve(track.artworkPath),
            onTap: () => player.playQueue(
              tracks,
              index,
              documentsPath: library.documentsPath,
            ),
            onArtistTap: track.artistKey == null
                ? null
                : () => _openArtist(context, library, player, track),
          );
        },
      ),
    );
  }
}

class _ArtistsTab extends StatelessWidget {
  const _ArtistsTab({required this.library, required this.player});

  final LibraryController library;
  final PlayerController player;

  @override
  Widget build(BuildContext context) {
    final artists = library.artists;
    if (artists.isEmpty) {
      return const Center(child: Text('No artists yet'));
    }
    return ListView.builder(
      itemCount: artists.length,
      itemBuilder: (context, index) {
        final artist = artists[index];
        return ListTile(
          leading: const CircleAvatar(child: Icon(Icons.person_outline)),
          title: Text(artist.name),
          subtitle: Text(
            '${artist.trackCount} song${artist.trackCount == 1 ? '' : 's'}',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (context) =>
                  ArtistPage(artist: artist, library: library, player: player),
            ),
          ),
        );
      },
    );
  }
}

class _AlbumsTab extends StatelessWidget {
  const _AlbumsTab({required this.library, required this.player});

  final LibraryController library;
  final PlayerController player;

  @override
  Widget build(BuildContext context) {
    final albums = library.albums;
    if (albums.isEmpty) {
      return const Center(child: Text('No albums yet'));
    }
    return ListView.builder(
      itemCount: albums.length,
      itemBuilder: (context, index) {
        final album = albums[index];
        return ListTile(
          leading: const CircleAvatar(child: Icon(Icons.album_outlined)),
          title: Text(album.name),
          subtitle: Text(
            '${album.trackCount} song${album.trackCount == 1 ? '' : 's'}',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (context) =>
                  AlbumPage(album: album, library: library, player: player),
            ),
          ),
        );
      },
    );
  }
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary({required this.library});

  final LibraryController library;

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        const SizedBox(height: 80),
        const Icon(Icons.library_music, size: 72),
        const SizedBox(height: 16),
        Center(
          child: Text(
            'No music yet',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 8),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            'Tap + to pick songs from Files, or drop them into '
            'On My iPhone / Rhymez in Explorer.',
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}

/// Opens the page of the artist behind [track].
void _openArtist(
  BuildContext context,
  LibraryController library,
  PlayerController player,
  LibraryTrack track,
) {
  final artist = library.artists.firstWhere(
    (candidate) => candidate.key == track.artistKey,
    orElse: () => ArtistSummary(
      key: track.artistKey!,
      name: track.displayArtist,
      trackCount: 0,
    ),
  );
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (context) =>
          ArtistPage(artist: artist, library: library, player: player),
    ),
  );
}
