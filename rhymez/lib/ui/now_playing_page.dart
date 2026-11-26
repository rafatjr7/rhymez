import 'package:alaa_core/alaa_core.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import '../library/library_controller.dart';
import '../library/library_models.dart';
import '../player/player_controller.dart';
import 'artwork_image.dart';
import 'artwork_palette.dart';
import 'rhymez_theme.dart';
import 'track_actions.dart';
import 'track_tile.dart';

/// The player's background, in the colour of the cover.
///
/// The colour is read from the cover itself, so every song is played in its
/// own light. When there is no cover — or the cover cannot be read — the
/// player keeps its dark wine background.
class AdaptiveArtworkBackground extends StatefulWidget {
  const AdaptiveArtworkBackground({
    super.key,
    required this.path,
    required this.child,
  });

  final String? path;
  final Widget child;

  @override
  State<AdaptiveArtworkBackground> createState() =>
      _AdaptiveArtworkBackgroundState();
}

class _AdaptiveArtworkBackgroundState
    extends State<AdaptiveArtworkBackground> {
  Color? _tint;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant AdaptiveArtworkBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) _load();
  }

  Future<void> _load() async {
    final color = await ArtworkPalette.dominant(widget.path);
    if (!mounted) return;
    setState(() {
      _tint = color == null ? null : ArtworkPalette.backgroundFor(color);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tint = _tint;
    if (tint == null) return widget.child;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [tint, const Color(0xFF210D18)],
        ),
      ),
      child: widget.child,
    );
  }
}

class NowPlayingPage extends StatelessWidget {
  const NowPlayingPage({
    super.key,
    required this.library,
    required this.player,
  });
  final LibraryController library;
  final PlayerController player;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([player, library]),
    builder: (context, _) {
      final track = player.current;
      return Scaffold(
        backgroundColor: const Color(0xFF210D18),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          centerTitle: true,
          leading: IconButton(
            tooltip: 'Close player',
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
            onPressed: () => Navigator.maybePop(context),
          ),
          title: const Text(
            'NOW PLAYING',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 2,
            ),
          ),
          actions: [
            if (track != null)
              IconButton(
                tooltip: 'Song options',
                icon: const Icon(Icons.more_horiz),
                onPressed: () =>
                    showTrackActions(context, library, player, track),
              ),
          ],
        ),
        body: track == null
            ? const Center(child: Text('Choose a song from your library'))
            : AdaptiveArtworkBackground(
                path: library.resolve(track.artworkPath),
                child: SafeArea(
                  top: false,
                  child: LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth > 520
                        ? 520.0
                        : constraints.maxWidth;
                    final artSize = (width - 48).clamp(0.0, 330.0);
                    return Align(
                      alignment: Alignment.topCenter,
                      child: SizedBox(
                        width: width,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(24, 10, 24, 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Center(
                                child: ArtworkImage(
                                  path: library.resolve(track.artworkPath),
                                  size: artSize,
                                  radius: 20,
                                ),
                              ),
                              const SizedBox(height: 26),
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          track.displayTitle,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 29,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -0.7,
                                          ),
                                        ),
                                        const SizedBox(height: 7),
                                        InkWell(
                                          onTap: track.artistKey == null
                                              ? null
                                              : () => openTrackArtist(
                                                  context,
                                                  library,
                                                  player,
                                                  track,
                                                ),
                                          child: Text(
                                            track.displayArtist,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 16,
                                              color: RhymezTheme.muted,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: library.isFavorite(track)
                                        ? 'Remove from favorites'
                                        : 'Add to favorites',
                                    onPressed: () =>
                                        library.toggleFavorite(track),
                                    icon: Icon(
                                      library.isFavorite(track)
                                          ? Icons.favorite
                                          : Icons.favorite_border,
                                      color: library.isFavorite(track)
                                          ? RhymezTheme.pink
                                          : Colors.white,
                                      size: 28,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 18),
                              if (player.error != null)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Semantics(
                                    liveRegion: true,
                                    child: Text(
                                      player.error!,
                                      style: TextStyle(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.error,
                                      ),
                                    ),
                                  ),
                                ),
                              Slider(
                                padding: EdgeInsets.zero,
                                value: player.position.inMilliseconds
                                    .toDouble()
                                    .clamp(
                                      0,
                                      player.duration.inMilliseconds > 0
                                          ? player.duration.inMilliseconds
                                                .toDouble()
                                          : 1,
                                    ),
                                max: player.duration.inMilliseconds > 0
                                    ? player.duration.inMilliseconds.toDouble()
                                    : 1,
                                onChanged: player.duration == Duration.zero
                                    ? null
                                    : (value) => player.seek(
                                        Duration(milliseconds: value.round()),
                                      ),
                                semanticFormatterCallback: (value) =>
                                    TrackTile.formatDuration(
                                      Duration(milliseconds: value.round()),
                                    ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    TrackTile.formatDuration(player.position),
                                    style: const TextStyle(
                                      color: RhymezTheme.muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                  Text(
                                    '-${TrackTile.formatDuration(player.duration > player.position ? player.duration - player.position : Duration.zero)}',
                                    style: const TextStyle(
                                      color: RhymezTheme.muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 20),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  IconButton(
                                    tooltip: player.shuffleEnabled
                                        ? 'Shuffle on'
                                        : 'Shuffle off',
                                    isSelected: player.shuffleEnabled,
                                    onPressed: player.toggleShuffle,
                                    icon: Icon(
                                      Icons.shuffle_rounded,
                                      size: 24,
                                      color: player.shuffleEnabled
                                          ? RhymezTheme.pink
                                          : Colors.white,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Previous song',
                                    onPressed: player.previous,
                                    icon: const Icon(
                                      Icons.skip_previous_rounded,
                                      size: 36,
                                    ),
                                  ),
                                  SizedBox(
                                    width: 72,
                                    height: 72,
                                    child: FilledButton(
                                      style: FilledButton.styleFrom(
                                        padding: EdgeInsets.zero,
                                        shape: const CircleBorder(),
                                      ),
                                      onPressed: player.buffering
                                          ? null
                                          : player.toggle,
                                      child: player.buffering
                                          ? const SizedBox(
                                              width: 26,
                                              height: 26,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white,
                                              ),
                                            )
                                          : Icon(
                                              player.playing
                                                  ? Icons.pause_rounded
                                                  : Icons.play_arrow_rounded,
                                              size: 40,
                                            ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Next song',
                                    onPressed: player.next,
                                    icon: const Icon(
                                      Icons.skip_next_rounded,
                                      size: 36,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: switch (player.repeatMode) {
                                      LoopMode.off => 'Repeat off',
                                      LoopMode.all => 'Repeat all',
                                      LoopMode.one => 'Repeat one',
                                    },
                                    onPressed: player.cycleRepeat,
                                    icon: Icon(
                                      player.repeatMode == LoopMode.one
                                          ? Icons.repeat_one_rounded
                                          : Icons.repeat_rounded,
                                      size: 24,
                                      color: player.repeatMode == LoopMode.off
                                          ? Colors.white
                                          : RhymezTheme.pink,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 24),
                              _LyricsPreview(
                                track: track,
                                position: player.position,
                                onOpen: () => _openLyrics(context, track),
                              ),
                              const SizedBox(height: 20),
                              TextButtonTheme(
                                data: TextButtonThemeData(
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 12,
                                    ),
                                    textStyle: Theme.of(context)
                                        .textTheme
                                        .labelMedium!
                                        .copyWith(fontSize: 12),
                                    minimumSize: const Size(0, 44),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: TextButton.icon(
                                        onPressed: () =>
                                            _openLyrics(context, track),
                                        icon: const Icon(
                                          Icons.lyrics_outlined,
                                          size: 18,
                                        ),
                                        label: const Text('Lyrics'),
                                      ),
                                    ),
                                    Expanded(
                                      child: TextButton.icon(
                                        onPressed: () => _openQueue(context),
                                        icon: const Icon(
                                          Icons.queue_music_rounded,
                                          size: 18,
                                        ),
                                        label: Text(
                                          'Queue · ${player.queue.length}',
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: TextButton.icon(
                                        onPressed: () =>
                                            _openSleepTimer(context),
                                        icon: const Icon(
                                          Icons.timer_outlined,
                                          size: 18,
                                        ),
                                        label: Text(
                                          player.sleepRemaining == null
                                              ? 'Sleep timer'
                                              : TrackTile.formatDuration(
                                                  player.sleepRemaining!,
                                                ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                  ),
                ),
              ),
      );
    },
  );

  void _openLyrics(BuildContext context, LibraryTrack track) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: LyricsPanel(track: track, player: player),
      ),
    );
  }

  void _openQueue(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: SafeArea(
          child: AnimatedBuilder(
            animation: player,
            builder: (context, _) {
              final queue = player.queue;
              return Column(
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(22, 0, 22, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Play queue',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          'Drag to reorder',
                          style: TextStyle(
                            fontSize: 12,
                            color: RhymezTheme.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: queue.isEmpty
                        ? const Center(child: Text('Your queue is empty'))
                        : ReorderableListView.builder(
                            buildDefaultDragHandles: false,
                            itemCount: queue.length,
                            onReorderItem: player.moveQueueItem,
                            itemBuilder: (context, index) {
                              final item = queue[index];
                              return ListTile(
                                key: ValueKey(item.id),
                                leading: ReorderableDragStartListener(
                                  index: index,
                                  child: const SizedBox(
                                    width: 44,
                                    height: 48,
                                    child: Icon(
                                      Icons.drag_handle,
                                      color: RhymezTheme.muted,
                                    ),
                                  ),
                                ),
                                title: Text(
                                  item.displayTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: item.id == player.current?.id
                                        ? RhymezTheme.pink
                                        : Colors.white,
                                  ),
                                ),
                                subtitle: Text(
                                  item.displayArtist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onTap: () => player.jumpTo(index),
                                trailing: IconButton(
                                  tooltip: 'Remove from queue',
                                  icon: const Icon(Icons.close, size: 20),
                                  onPressed: () =>
                                      player.removeQueueItem(index),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  void _openSleepTimer(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: Text(
                'Sleep timer',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
              ),
            ),
            for (final minutes in [15, 30, 45, 60])
              ListTile(
                leading: const Icon(Icons.timer_outlined),
                title: Text('$minutes minutes'),
                onTap: () {
                  player.setSleepTimer(Duration(minutes: minutes));
                  Navigator.pop(sheetContext);
                },
              ),
            if (player.sleepUntil != null)
              ListTile(
                leading: const Icon(Icons.timer_off_outlined),
                title: const Text('Turn timer off'),
                onTap: () {
                  player.setSleepTimer(null);
                  Navigator.pop(sheetContext);
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _LyricsPreview extends StatelessWidget {
  const _LyricsPreview({
    required this.track,
    required this.position,
    required this.onOpen,
  });
  final LibraryTrack track;
  final Duration position;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final document = parseLrc(track.lyrics ?? '');
    final active = document.lineAt(position);
    final index = active == null ? 0 : document.lines.indexOf(active);
    final lines = document.isSynced
        ? document.lines
              .skip(index)
              .take(2)
              .map((line) => line.text.isEmpty ? 'Instrumental' : line.text)
              .toList()
        : (track.lyrics ?? '')
              .split('\n')
              .where((line) => line.trim().isNotEmpty)
              .take(2)
              .toList();
    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          children: lines.isEmpty
              ? [
                  const Text(
                    'Lyrics will appear here when available.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: RhymezTheme.muted, fontSize: 13),
                  ),
                ]
              : [
                  for (final (index, line) in lines.indexed)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        line,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: index == 0 ? 18 : 16,
                          fontWeight: FontWeight.w600,
                          color: index == 0 ? Colors.white : RhymezTheme.muted,
                        ),
                      ),
                    ),
                ],
        ),
      ),
    );
  }
}

class LyricsPanel extends StatefulWidget {
  const LyricsPanel({super.key, required this.track, required this.player});
  final LibraryTrack track;
  final PlayerController player;
  @override
  State<LyricsPanel> createState() => _LyricsPanelState();
}

class _LyricsPanelState extends State<LyricsPanel> {
  late final LrcDocument _document = parseLrc(widget.track.lyrics ?? '');
  late final List<GlobalKey> _keys = List.generate(
    _document.lines.length,
    (_) => GlobalKey(),
  );
  int _lastActive = -1;
  bool _follow = true;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.player,
    builder: (context, _) {
      final sameTrack = widget.player.current?.id == widget.track.id;
      final active = sameTrack
          ? _document.lineAt(widget.player.position)
          : null;
      final activeIndex = active == null ? -1 : _document.lines.indexOf(active);
      if (_follow && activeIndex >= 0 && activeIndex != _lastActive) {
        _lastActive = activeIndex;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final lineContext = _keys[activeIndex].currentContext;
          if (lineContext != null) {
            Scrollable.ensureVisible(
              lineContext,
              alignment: 0.35,
              duration: const Duration(milliseconds: 300),
            );
          }
        });
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.track.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _document.isSynced ? 'Tap a line to seek' : 'Lyrics',
                        style: const TextStyle(
                          color: RhymezTheme.muted,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_document.isSynced)
                  IconButton(
                    tooltip: _follow
                        ? 'Stop following lyrics'
                        : 'Follow lyrics',
                    onPressed: () => setState(() {
                      _follow = !_follow;
                      _lastActive = -1;
                    }),
                    icon: Icon(
                      Icons.my_location,
                      color: _follow ? RhymezTheme.pink : RhymezTheme.muted,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 80),
              child: _document.isSynced
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (index, line) in _document.lines.indexed)
                          Padding(
                            key: _keys[index],
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: InkWell(
                              onTap: !sameTrack
                                  ? null
                                  : () => widget.player.seek(line.time),
                              child: Text(
                                line.text.isEmpty ? 'Instrumental' : line.text,
                                style: TextStyle(
                                  fontSize: 23,
                                  height: 1.4,
                                  fontWeight: FontWeight.w600,
                                  color: line == active
                                      ? RhymezTheme.pink
                                      : RhymezTheme.muted,
                                ),
                              ),
                            ),
                          ),
                      ],
                    )
                  : Text(
                      widget.track.hasLyrics
                          ? widget.track.lyrics!
                          : 'No lyrics available for this song yet.',
                      style: const TextStyle(fontSize: 21, height: 1.7),
                    ),
            ),
          ),
        ],
      );
    },
  );
}
