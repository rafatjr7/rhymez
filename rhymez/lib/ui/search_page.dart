/// Search across titles, artists and albums.
library;

import 'package:flutter/material.dart';

import '../library/library_controller.dart';
import '../library/library_models.dart';
import '../player/player_controller.dart';
import 'track_tile.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({
    super.key,
    required this.library,
    required this.player,
  });

  final LibraryController library;
  final PlayerController player;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final TextEditingController _query = TextEditingController();
  List<LibraryTrack> _results = const [];

  @override
  void initState() {
    super.initState();
    _runSearch('');
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _runSearch(String value) async {
    final results = await widget.library.search(value);
    if (!mounted) return;
    setState(() => _results = results);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _query,
          autofocus: false,
          textInputAction: TextInputAction.search,
          onChanged: _runSearch,
          decoration: const InputDecoration(
            hintText: 'Songs, artists, albums',
            border: InputBorder.none,
          ),
        ),
      ),
      body: _results.isEmpty
          ? const Center(child: Text('Type to search your library'))
          : ListView.builder(
              itemCount: _results.length,
              itemBuilder: (context, index) {
                final track = _results[index];
                return TrackTile(
                  track: track,
                  artworkPath: widget.library.resolve(track.artworkPath),
                  onTap: () => widget.player.playQueue(
                    _results,
                    index,
                    documentsPath: widget.library.documentsPath,
                  ),
                );
              },
            ),
    );
  }
}
