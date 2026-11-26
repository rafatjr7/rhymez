import 'package:flutter/material.dart';
import '../library/library_controller.dart';
import '../player/player_controller.dart';
import 'rhymez_theme.dart';
import 'track_actions.dart';
import 'track_tile.dart';

class ImportsPage extends StatefulWidget {
  const ImportsPage({super.key, required this.library, required this.player});
  final LibraryController library;
  final PlayerController player;
  @override
  State<ImportsPage> createState() => _ImportsPageState();
}

class _ImportsPageState extends State<ImportsPage> {
  bool _clearing = false;

  Future<void> _clearCache() async {
    setState(() => _clearing = true);
    final cleared = await widget.library.clearArtworkCache();
    if (!mounted) return;
    setState(() => _clearing = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          cleared == 0
              ? 'The cover cache was already empty'
              : 'Cleared $cleared covers',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([widget.library, widget.player]),
    builder: (context, _) {
      final recent = widget.library.tracks.toList()
        ..sort((a, b) => b.addedAt.compareTo(a.addedAt));
      return SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
          children: [
            const Text(
              'Imports',
              style: TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.w800,
                letterSpacing: -1,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Bring your music with you.',
              style: TextStyle(color: RhymezTheme.muted, fontSize: 16),
            ),
            const SizedBox(height: 28),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: RhymezTheme.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: RhymezTheme.muted.withValues(alpha: 0.2)),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.folder_open_outlined,
                    color: RhymezTheme.pink,
                    size: 30,
                  ),
                  SizedBox(height: 16),
                  Text(
                    'Drop files into Rhymez',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Open Files, go to On My iPhone / Rhymez, and copy your music in. Rhymez notices new files on its own and fills in artwork and lyrics for them.',
                    style: TextStyle(color: RhymezTheme.muted, height: 1.5),
                  ),
                ],
              ),
            ),
            if (widget.library.busy) ...[
              const SizedBox(height: 20),
              const LinearProgressIndicator(),
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: const Text(
                  'Looking for new music…',
                  style: TextStyle(color: RhymezTheme.muted),
                ),
              ),
            ],
            const SizedBox(height: 28),
            const Divider(),
            const SizedBox(height: 18),
            const Text(
              'Storage',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              'The covers Rhymez fetched are kept on the phone so they show up at once. Clearing them frees the space, and the songs look their covers up again.',
              style: TextStyle(color: RhymezTheme.muted, height: 1.5),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _clearing ? null : _clearCache,
              icon: const Icon(Icons.cleaning_services_outlined),
              label: const Text('Clear cover cache'),
            ),
            if (_clearing) ...[
              const SizedBox(height: 14),
              const LinearProgressIndicator(),
            ],
            if (widget.library.message != null) ...[
              const SizedBox(height: 16),
              Semantics(
                liveRegion: true,
                child: Text(
                  widget.library.message!,
                  style: const TextStyle(height: 1.5),
                ),
              ),
            ],
            if (recent.isNotEmpty) ...[
              const SizedBox(height: 30),
              const Text(
                'Recently added',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              for (final (index, track) in recent.indexed)
                TrackTile(
                  track: track,
                  artworkPath: widget.library.resolve(track.artworkPath),
                  onTap: () => widget.player.playQueue(
                    recent,
                    index,
                    documentsPath: widget.library.documentsPath,
                  ),
                  onMore: () => showTrackActions(
                    context,
                    widget.library,
                    widget.player,
                    track,
                  ),
                ),
            ],
          ],
        ),
      );
    },
  );
}
