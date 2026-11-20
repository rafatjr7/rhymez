/// Playback, and the queue behind it.
library;

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path/path.dart' as p;

import '../library/library_models.dart';

/// Wraps `just_audio` so the UI never touches the plugin directly.
///
/// The audio player itself is created on first use, which keeps the app usable
/// — and testable — on a machine with no audio stack.
class PlayerController extends ChangeNotifier {
  AudioPlayer? _player;
  List<LibraryTrack> _queue = const [];

  LibraryTrack? current;
  bool playing = false;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;

  /// Called whenever a new track starts, so the library can count the play.
  void Function(LibraryTrack track)? onTrackStarted;

  AudioPlayer get _audio => _player ??= _createPlayer();

  AudioPlayer _createPlayer() {
    final player = AudioPlayer();
    player.playerStateStream.listen((state) {
      playing = state.playing;
      notifyListeners();
    });
    player.positionStream.listen((value) {
      position = value;
      notifyListeners();
    });
    player.durationStream.listen((value) {
      duration = value ?? Duration.zero;
      notifyListeners();
    });
    player.currentIndexStream.listen((index) {
      if (index == null || index < 0 || index >= _queue.length) return;
      final track = _queue[index];
      current = track;
      onTrackStarted?.call(track);
      notifyListeners();
    });
    return player;
  }

  /// Plays [tracks] starting at [index]. Files are read from [documentsPath].
  Future<void> playQueue(
    List<LibraryTrack> tracks,
    int index, {
    required String documentsPath,
  }) async {
    if (tracks.isEmpty) return;
    _queue = tracks;
    current = tracks[index];

    final sources = <AudioSource>[
      for (final track in tracks)
        AudioSource.file(
          p.join(documentsPath, track.relPath),
          tag: MediaItem(
            id: track.id,
            title: track.displayTitle,
            artist: track.displayArtist,
            album: track.displayAlbum,
            duration: track.duration,
          ),
        ),
    ];

    await _audio.setAudioSources(sources, initialIndex: index);
    await _audio.play();
    notifyListeners();
  }

  Future<void> toggle() async {
    if (playing) {
      await _audio.pause();
    } else {
      await _audio.play();
    }
  }

  Future<void> next() => _audio.seekToNext();

  Future<void> previous() => _audio.seekToPrevious();

  Future<void> seek(Duration position) => _audio.seek(position);

  Future<void> stop() async {
    await _audio.stop();
    playing = false;
    notifyListeners();
  }
}
