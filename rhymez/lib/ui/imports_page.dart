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
  final _link = TextEditingController();
  String? _validation;
  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _download() async {
    if (widget.library.busy) return;
    final value = _link.text.trim();
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !['http', 'https'].contains(uri.scheme) ||
        !(uri.host == 'youtu.be' ||
            uri.host == 'youtube.com' ||
            uri.host.endsWith('.youtube.com'))) {
      setState(() => _validation = 'Enter a valid YouTube link');
      return;
    }
    setState(() => _validation = null);
    FocusScope.of(context).unfocus();
    await widget.library.downloadFromYouTube(value);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([widget.library, widget.player]),
    builder: (context, _) {
      final imported = widget.library.tracks
          .where((track) => track.relPath.startsWith('YouTube/'))
          .toList();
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
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.folder_open_outlined,
                color: RhymezTheme.pink,
                size: 30,
              ),
              title: const Text(
                'Import from Files',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Audio files from your phone, cloud drives or connected storage.',
                style: TextStyle(color: RhymezTheme.muted, height: 1.5),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: widget.library.busy
                  ? null
                  : widget.library.importFromPicker,
            ),
            const SizedBox(height: 22),
            const Divider(),
            const SizedBox(height: 22),
            const Text(
              'From a YouTube link',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              'Save audio you have permission to keep offline.',
              style: TextStyle(color: RhymezTheme.muted, height: 1.5),
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _link,
              autocorrect: false,
              keyboardType: TextInputType.url,
              enabled: !widget.library.busy,
              onSubmitted: (_) => _download(),
              decoration: InputDecoration(
                hintText: 'Paste a YouTube link',
                prefixIcon: const Icon(Icons.link),
                errorText: _validation,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: widget.library.busy ? null : _download,
              icon: const Icon(Icons.download_outlined),
              label: const Text('Add to library'),
            ),
            if (widget.library.busy) ...[
              const SizedBox(height: 20),
              const LinearProgressIndicator(),
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: const Text(
                  'Adding your music…',
                  style: TextStyle(color: RhymezTheme.muted),
                ),
              ),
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
            const SizedBox(height: 28),
            const Text(
              'You can also drop files into On My iPhone / Rhymez. They appear in your library automatically.',
              style: TextStyle(
                color: RhymezTheme.muted,
                fontSize: 13,
                height: 1.6,
              ),
            ),
            if (imported.isNotEmpty) ...[
              const SizedBox(height: 30),
              const Text(
                'Added from YouTube',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              for (final (index, track) in imported.indexed)
                TrackTile(
                  track: track,
                  artworkPath: widget.library.resolve(track.artworkPath),
                  onTap: () => widget.player.playQueue(
                    imported,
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
