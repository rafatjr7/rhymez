/// The full-screen player, with the lyrics of the track that is playing.
library;

import 'package:alaa_core/alaa_core.dart';
import 'package:flutter/material.dart';

import '../library/library_controller.dart';
import '../library/library_models.dart';
import '../player/player_controller.dart';
import 'artwork_image.dart';
import 'artist_page.dart';

class NowPlayingPage extends StatelessWidget {
  const NowPlayingPage({
    super.key,
    required this.library,
    required this.player,
  });

  final LibraryController library;
  final PlayerController player;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Now Playing')),
      body: AnimatedBuilder(
        animation: player,
        builder: (context, _) {
          final track = player.current;
          if (track == null) {
            return const Center(child: Text('Nothing is playing'));
          }
          return ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Center(
                child: ArtworkImage(
                  path: library.resolve(track.artworkPath),
                  size: 260,
                  radius: 16,
                ),
              ),
              const SizedBox(height: 28),
              Text(
                track.displayTitle,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                track.displayArtist,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(height: 24),
              Slider(
                value: player.position.inMilliseconds
                    .clamp(0, player.duration.inMilliseconds)
                    .toDouble(),
                max: player.duration.inMilliseconds.toDouble() == 0
                    ? 1
                    : player.duration.inMilliseconds.toDouble(),
                onChanged: (value) =>
                    player.seek(Duration(milliseconds: value.round())),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(_format(player.position)),
                  Text(_format(player.duration)),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    iconSize: 36,
                    onPressed: player.previous,
                    icon: const Icon(Icons.skip_previous),
                  ),
                  const SizedBox(width: 24),
                  IconButton.filled(
                    iconSize: 36,
                    onPressed: player.toggle,
                    icon: Icon(player.playing ? Icons.pause : Icons.play_arrow),
                  ),
                  const SizedBox(width: 24),
                  IconButton(
                    iconSize: 36,
                    onPressed: player.next,
                    icon: const Icon(Icons.skip_next),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              if (track.hasLyrics)
                _LyricsCard(track: track, position: player.position)
              else
                const Text(
                  'No lyrics for this track yet.',
                  textAlign: TextAlign.center,
                ),
              if (track.artistKey != null) ...[
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () => _openArtist(context, track),
                  icon: const Icon(Icons.person_outline),
                  label: Text('All songs by ${track.displayArtist}'),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  void _openArtist(BuildContext context, LibraryTrack track) {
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

  static String _format(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
}

class _LyricsCard extends StatelessWidget {
  const _LyricsCard({required this.track, required this.position});

  final LibraryTrack track;
  final Duration position;

  @override
  Widget build(BuildContext context) {
    final document = parseLrc(track.lyrics ?? '');
    final theme = Theme.of(context);

    if (!document.isSynced) {
      final plain = (track.lyrics ?? '').trim().split('\n').take(8).join('\n');
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(plain, style: theme.textTheme.bodyMedium),
        ),
      );
    }

    final active = document.lineAt(position);
    final window = <LyricLine>[];
    for (final line in document.lines) {
      if (line.time <= position) {
        if (window.isNotEmpty) window.removeAt(0);
        window.add(line);
      }
      if (window.length >= 5) break;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final line in window)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  line.text.isEmpty ? '♪' : line.text,
                  style: line == active
                      ? theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.primary,
                        )
                      : theme.textTheme.bodyMedium,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
