/// The YouTube screen: paste a link, get the song.
library;

import 'package:flutter/material.dart';

import '../library/library_controller.dart';
import '../player/player_controller.dart';
import 'track_tile.dart';

class YouTubePage extends StatefulWidget {
  const YouTubePage({
    super.key,
    required this.library,
    required this.player,
  });

  final LibraryController library;
  final PlayerController player;

  @override
  State<YouTubePage> createState() => _YouTubePageState();
}

class _YouTubePageState extends State<YouTubePage> {
  final TextEditingController _link = TextEditingController();
  final FocusNode _focus = FocusNode();

  @override
  void dispose() {
    _link.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _download() async {
    final url = _link.text.trim();
    if (url.isEmpty) return;
    _focus.unfocus();
    await widget.library.downloadFromYouTube(url);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('YouTube')),
      body: AnimatedBuilder(
        animation: widget.library,
        builder: (context, _) {
          final downloaded = widget.library.tracks
              .where((track) => track.relPath.startsWith('YouTube/'))
              .toList();

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                controller: _link,
                focusNode: _focus,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: 'Paste a YouTube link',
                  hintText: 'https://youtube.com/watch?v=…',
                  prefixIcon: const Icon(Icons.link),
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.download),
                    tooltip: 'Download',
                    onPressed: widget.library.busy ? null : _download,
                  ),
                ),
                onSubmitted: (_) => _download(),
              ),
              const SizedBox(height: 16),
              if (widget.library.busy)
                const LinearProgressIndicator()
              else if (widget.library.message != null)
                Text(
                  widget.library.message!,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              const SizedBox(height: 24),
              if (downloaded.isNotEmpty) ...[
                Text(
                  'Downloaded',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                for (final track in downloaded)
                  TrackTile(
                    track: track,
                    artworkPath: widget.library.resolve(track.artworkPath),
                    onTap: () => widget.player.playQueue(
                      downloaded,
                      downloaded.indexOf(track),
                      documentsPath: widget.library.documentsPath,
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}
