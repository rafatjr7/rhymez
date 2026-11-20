/// Rhymez core — the rules.
///
/// Pure Dart. No Flutter, no `dart:io`. Everything here is unit-testable on any
/// machine in about a second, with no phone and no signing. That is the entire
/// point of this package: platform adapters do the I/O and hand plain data in.
library;

export 'src/artwork_client.dart';
export 'src/cache_key.dart';
export 'src/filename_parser.dart';
export 'src/lrc_parser.dart';
export 'src/lyrics_client.dart';
export 'src/sidecar_matcher.dart';
export 'src/song_matcher.dart';
export 'src/stability.dart';
export 'src/track.dart';
export 'src/youtube_metadata_client.dart';