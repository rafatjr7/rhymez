import 'package:flutter/material.dart';
import '../library/library_controller.dart';
import '../player/player_controller.dart';
import 'rhymez_theme.dart';
import 'track_actions.dart';
import 'track_tile.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.library, required this.player});
  final LibraryController library;
  final PlayerController player;
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _query = TextEditingController();
  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([widget.library, widget.player]),
    builder: (context, _) {
      final query = _query.text.trim().toLowerCase();
      final results = widget.library.tracks
          .where(
            (track) =>
                query.isEmpty ||
                [
                  track.displayTitle,
                  track.displayArtist,
                  track.displayAlbum,
                ].any((value) => value.toLowerCase().contains(query)),
          )
          .toList();
      if (query.isEmpty) results.sort((a, b) => b.addedAt.compareTo(a.addedAt));
      return SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(22, 28, 22, 18),
              child: Text(
                'Search',
                style: TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: TextField(
                key: const Key('global-search'),
                controller: _query,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Songs, artists, albums',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(_query.clear),
                        ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 12),
              child: Text(
                query.isEmpty
                    ? 'Recently added'
                    : '${results.length} results',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Expanded(
              child: results.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          query.isEmpty
                              ? 'Import some music to start searching.'
                              : 'No songs match your search.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: RhymezTheme.muted),
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: results.length,
                      itemBuilder: (context, index) {
                        final track = results[index];
                        return TrackTile(
                          track: track,
                          artworkPath: widget.library.resolve(
                            track.artworkPath,
                          ),
                          isPlaying: widget.player.current?.id == track.id,
                          onTap: () => widget.player.playQueue(
                            results,
                            index,
                            documentsPath: widget.library.documentsPath,
                          ),
                          onArtistTap: track.artistKey == null
                              ? null
                              : () => openTrackArtist(
                                  context,
                                  widget.library,
                                  widget.player,
                                  track,
                                ),
                          onMore: () => showTrackActions(
                            context,
                            widget.library,
                            widget.player,
                            track,
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      );
    },
  );
}
