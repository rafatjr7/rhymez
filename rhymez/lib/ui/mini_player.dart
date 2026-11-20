import 'package:flutter/material.dart';
import '../player/player_controller.dart';
import 'artwork_image.dart';
import 'rhymez_theme.dart';

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({
    super.key,
    required this.player,
    required this.artworkPath,
    required this.onOpen,
  });
  final PlayerController player;
  final String? artworkPath;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final track = player.current;
    if (track == null) return const SizedBox.shrink();
    final progress = player.duration.inMilliseconds <= 0
        ? 0.0
        : (player.position.inMilliseconds / player.duration.inMilliseconds)
              .clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Material(
        color: RhymezTheme.surface,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('mini-player'),
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 6, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    ArtworkImage(path: artworkPath, size: 44, radius: 9),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            track.displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            track.displayArtist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: RhymezTheme.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: player.playing ? 'Pause' : 'Play',
                      onPressed: player.toggle,
                      icon: Icon(
                        player.playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: 30,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Next song',
                      onPressed: player.next,
                      icon: const Icon(Icons.skip_next_rounded, size: 27),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: progress,
                  minHeight: 2,
                  borderRadius: BorderRadius.circular(2),
                  backgroundColor: const Color(0xFF3A3946),
                  color: RhymezTheme.pink,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
