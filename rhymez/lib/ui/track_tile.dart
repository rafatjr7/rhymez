/// One track in a list.
library;

import 'package:flutter/material.dart';

import '../library/library_models.dart';
import 'artwork_image.dart';

class TrackTile extends StatelessWidget {
  const TrackTile({
    super.key,
    required this.track,
    required this.artworkPath,
    this.onTap,
    this.onArtistTap,
  });

  final LibraryTrack track;
  final String? artworkPath;
  final VoidCallback? onTap;
  final VoidCallback? onArtistTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final artistStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.primary,
    );

    return ListTile(
      onTap: onTap,
      leading: ArtworkImage(path: artworkPath),
      title: Text(
        track.displayTitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Row(
        children: [
          Flexible(
            child: onArtistTap == null
                ? Text(
                    track.displayArtist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  )
                : GestureDetector(
                    onTap: onArtistTap,
                    child: Text(
                      track.displayArtist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: artistStyle,
                    ),
                  ),
          ),
          if (track.album != null && track.album!.isNotEmpty) ...[
            const Text('  ·  '),
            Flexible(
              child: Text(
                track.displayAlbum,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ],
      ),
      trailing: track.duration == null
          ? null
          : Text(_formatDuration(track.duration!)),
    );
  }

  static String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
}
