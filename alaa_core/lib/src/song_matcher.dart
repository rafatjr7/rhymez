/// Deciding whether two names are the same song.
///
/// A search by name returns the neighbourhood, not the address: the live
/// version, the remix, the song of the same name by somebody else. Before a
/// picture is attached to a song, both the artist and the title have to line
/// up.
library;

/// Whether [hitArtist] and [hitTitle] describe the same recording as
/// [artist] and [title].
///
/// The artist must match word for word: `Eminem` does not match `Eminem
/// Remix`. The title allows for extras on the other side — `Ya Salem` matches
/// `Ya Salem (feat. …)` — but never for missing words: `Song` does not match
/// `Sonnet`.
///
/// Words that mark a different recording are refused: a remix, a live take
/// and a sped-up version all have their own cover, and that is not the poster
/// of the record. If the video itself asks for that version, the word is on
/// both sides and the match is allowed.
bool songMatches({
  required String artist,
  required String title,
  String? hitArtist,
  String? hitTitle,
}) {
  final wantedArtist = songTokens(artist);
  final wantedTitle = songTokens(title);
  final foundArtist = songTokens(hitArtist ?? '');
  final foundTitle = songTokens(hitTitle ?? '');

  if (wantedArtist.isEmpty || wantedTitle.isEmpty) return false;
  if (foundArtist.isEmpty || foundTitle.isEmpty) return false;

  if (!wantedArtist.difference(foundArtist).isEmpty) return false;
  if (!wantedTitle.difference(foundTitle).isEmpty) return false;

  for (final word in foundTitle.difference(wantedTitle)) {
    if (_differentRecordingWords.contains(word)) return false;
  }
  return true;
}

/// Words that mark a recording other than the one that was asked for.
const Set<String> _differentRecordingWords = {
  'acoustic',
  'bootleg',
  'club',
  'cover',
  'demo',
  'dub',
  'edit',
  'instrumental',
  'karaoke',
  'live',
  'mashup',
  'medley',
  'mix',
  'radio',
  'remix',
  'reversed',
  'rework',
  'slowed',
  'sped',
  'version',
};

/// The words of a name, lowercased and stripped of punctuation.
Set<String> songTokens(String value) {
  final cleaned = value
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim();
  if (cleaned.isEmpty) return const {};
  return cleaned.split(' ').where((token) => token.isNotEmpty).toSet();
}
