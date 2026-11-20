import 'dart:convert';

/// User collections live separately from imported metadata so enrichment never
/// overwrites a favorite or playlist membership.
class MusicPlaylist {
  MusicPlaylist({required this.id, required this.name, List<String>? trackIds})
    : trackIds = List.of(trackIds ?? const []);

  final String id;
  final String name;
  final List<String> trackIds;
}

class LibraryCollections {
  final Set<String> favorites = {};
  final List<MusicPlaylist> playlists = [];

  void restore(String? value) {
    if (value == null) return;
    final data = jsonDecode(value) as Map<String, dynamic>;
    favorites
      ..clear()
      ..addAll((data['favorites'] as List<dynamic>? ?? []).cast<String>());
    playlists
      ..clear()
      ..addAll(
        (data['playlists'] as List<dynamic>? ?? []).map((item) {
          final row = item as Map<String, dynamic>;
          return MusicPlaylist(
            id: row['id'] as String,
            name: row['name'] as String,
            trackIds: (row['tracks'] as List<dynamic>).cast<String>(),
          );
        }),
      );
  }

  String encode() => jsonEncode({
    'favorites': favorites.toList(),
    'playlists': [
      for (final playlist in playlists)
        {'id': playlist.id, 'name': playlist.name, 'tracks': playlist.trackIds},
    ],
  });
}
