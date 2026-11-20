import 'package:flutter/material.dart';
import '../library/library_controller.dart';
import '../player/player_controller.dart';
import 'imports_page.dart';
import 'library_page.dart';
import 'mini_player.dart';
import 'now_playing_page.dart';
import 'search_page.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.library, required this.player});
  final LibraryController library;
  final PlayerController player;
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final _tab = ValueNotifier<int>(0);
  final _contentNavigator = GlobalKey<NavigatorState>();

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  void _openPlayer() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) =>
            NowPlayingPage(library: widget.library, player: widget.player),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: NavigatorPopHandler<Object?>(
        onPopWithResult: (_) => _contentNavigator.currentState!.pop(),
        child: Navigator(
          key: _contentNavigator,
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => ValueListenableBuilder<int>(
              valueListenable: _tab,
              builder: (_, tab, _) => IndexedStack(
                index: tab,
                children: [
                  LibraryPage(library: widget.library, player: widget.player),
                  SearchPage(library: widget.library, player: widget.player),
                  ImportsPage(library: widget.library, player: widget.player),
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: Listenable.merge([widget.player, widget.library]),
            builder: (context, _) {
              final track = widget.player.current;
              if (track == null) return const SizedBox.shrink();
              return MiniPlayer(
                player: widget.player,
                artworkPath: widget.library.resolve(track.artworkPath),
                onOpen: _openPlayer,
              );
            },
          ),
          ValueListenableBuilder<int>(
            valueListenable: _tab,
            builder: (_, tab, _) => NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: (index) {
                _contentNavigator.currentState!.popUntil(
                  (route) => route.isFirst,
                );
                _tab.value = index;
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.library_music_outlined),
                  selectedIcon: Icon(Icons.library_music),
                  label: 'Library',
                ),
                NavigationDestination(
                  icon: Icon(Icons.search),
                  label: 'Search',
                ),
                NavigationDestination(
                  icon: Icon(Icons.download_outlined),
                  selectedIcon: Icon(Icons.download),
                  label: 'Imports',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
