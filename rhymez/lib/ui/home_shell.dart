/// The app shell: the tabs, and the mini player that follows you around.
library;

import 'package:flutter/material.dart';

import '../library/library_controller.dart';
import '../player/player_controller.dart';
import 'library_page.dart';
import 'mini_player.dart';
import 'now_playing_page.dart';
import 'search_page.dart';
import 'youtube_page.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.library,
    required this.player,
  });

  final LibraryController library;
  final PlayerController player;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          LibraryPage(library: widget.library, player: widget.player),
          SearchPage(library: widget.library, player: widget.player),
          YouTubePage(library: widget.library, player: widget.player),
          NowPlayingPage(library: widget.library, player: widget.player),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: widget.player,
            builder: (context, _) {
              final track = widget.player.current;
              if (track == null) return const SizedBox.shrink();
              return MiniPlayer(
                player: widget.player,
                artworkPath: widget.library.resolve(track.artworkPath),
                onOpen: () => setState(() => _tab = 2),
              );
            },
          ),
          NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (index) => setState(() => _tab = index),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.library_music_outlined),
                selectedIcon: Icon(Icons.library_music),
                label: 'Library',
              ),
              NavigationDestination(
                icon: Icon(Icons.search_outlined),
                selectedIcon: Icon(Icons.search),
                label: 'Search',
              ),
              NavigationDestination(
                icon: Icon(Icons.play_circle_outline),
                selectedIcon: Icon(Icons.play_circle),
                label: 'Playing',
              ),
              NavigationDestination(
                icon: Icon(Icons.smart_display_outlined),
                selectedIcon: Icon(Icons.smart_display),
                label: 'YouTube',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
