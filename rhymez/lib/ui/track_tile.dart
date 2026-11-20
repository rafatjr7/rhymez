import 'package:flutter/material.dart';
import '../library/library_models.dart';
import 'artwork_image.dart';
import 'rhymez_theme.dart';

class TrackTile extends StatelessWidget {
  const TrackTile({
    super.key,
    required this.track,
    required this.artworkPath,
    this.onTap,
    this.onArtistTap,
    this.onMore,
    this.isPlaying = false,
  });
  final LibraryTrack track;
  final String? artworkPath;
  final VoidCallback? onTap;
  final VoidCallback? onArtistTap;
  final VoidCallback? onMore;
  final bool isPlaying;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      minVerticalPadding: 4,
      onTap: onTap,
      leading: ArtworkImage(path: artworkPath, size: 50, radius: 10),
      title: Text(
        track.displayTitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: isPlaying ? RhymezTheme.pink : null,
        ),
      ),
      subtitle: onArtistTap == null
          ? Text(
              track.displayArtist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: RhymezTheme.muted),
            )
          : Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                onTap: onArtistTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Text(
                    track.displayArtist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: RhymezTheme.muted,
                    ),
                  ),
                ),
              ),
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (track.duration != null)
            Text(
              formatDuration(track.duration!),
              style: const TextStyle(fontSize: 12, color: RhymezTheme.muted),
            ),
          if (onMore != null)
            IconButton(
              tooltip: 'Song options',
              onPressed: onMore,
              icon: const Icon(Icons.more_horiz, size: 22),
            ),
        ],
      ),
    );
  }

  static String formatDuration(Duration duration) {
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '${duration.inMinutes}:$seconds';
  }
}
