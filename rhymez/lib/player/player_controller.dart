import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path/path.dart' as p;

import '../library/library_models.dart';

/// Playback state shared by the library, mini-player and expanded player.
class PlayerController extends ChangeNotifier {
  AudioPlayer? _player;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  List<LibraryTrack> _queue = [];
  Timer? _sleepTimer;
  bool _disposed = false;

  LibraryTrack? current;
  bool playing = false;
  bool buffering = false;
  bool shuffleEnabled = false;
  LoopMode repeatMode = LoopMode.off;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  DateTime? sleepUntil;
  String? error;

  List<LibraryTrack> get queue => List.unmodifiable(_queue);
  int get currentIndex => _queue.indexWhere((track) => track.id == current?.id);
  Duration? get sleepRemaining {
    final remaining = sleepUntil?.difference(DateTime.now());
    return remaining == null
        ? null
        : remaining.isNegative
        ? Duration.zero
        : remaining;
  }

  void Function(LibraryTrack track)? onTrackStarted;

  /// Called when the player knows how long a song is.
  ///
  /// The tags of a file do not always carry its length, but the file itself
  /// does, and the library shows the time of every song it knows.
  void Function(LibraryTrack track, Duration duration)? onDurationKnown;
  AudioPlayer get _audio => _player ??= _createPlayer();

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  AudioPlayer _createPlayer() {
    final player = AudioPlayer();
    _subscriptions.addAll([
      player.playerStateStream.listen((state) {
        playing = state.playing;
        buffering =
            state.processingState == ProcessingState.loading ||
            state.processingState == ProcessingState.buffering;
        _changed();
      }),
      player.positionStream.listen((value) {
        position = value;
        _changed();
      }),
      player.durationStream.listen((value) {
        duration = value ?? Duration.zero;
        if (value != null && value > Duration.zero && current != null) {
          onDurationKnown?.call(current!, value);
        }
        _changed();
      }),
      player.currentIndexStream.listen((index) {
        if (index == null || index < 0 || index >= _queue.length) return;
        final track = _queue[index];
        if (current?.id != track.id) onTrackStarted?.call(track);
        current = track;
        if (duration > Duration.zero) onDurationKnown?.call(track, duration);
        _changed();
      }),
      player.errorStream.listen((_) {
        error =
            'This song could not be played. Check that the file is still available.';
        buffering = false;
        _changed();
      }),
    ]);
    return player;
  }

  Future<void> _run(Future<void> Function() action) async {
    error = null;
    try {
      await action();
    } catch (_) {
      error = 'Playback did not work. Please try another song.';
      buffering = false;
    }
    _changed();
  }

  void _play() {
    unawaited(
      _audio.play().catchError((Object _) {
        error = 'This song could not be played.';
        buffering = false;
        _changed();
      }),
    );
  }

  Future<void> playQueue(
    List<LibraryTrack> tracks,
    int index, {
    required String documentsPath,
  }) async {
    if (index < 0 || index >= tracks.length) return;
    final sources = [
      for (final track in tracks)
        AudioSource.file(
          p.join(documentsPath, track.relPath),
          tag: MediaItem(
            id: track.id,
            title: track.displayTitle,
            artist: track.displayArtist,
            album: track.displayAlbum,
            duration: track.duration,
            artUri: track.hasArtwork
                ? File(p.join(documentsPath, track.artworkPath!)).uri
                : null,
          ),
        ),
    ];
    await _run(() async {
      _queue = List.of(tracks);
      current = tracks[index];
      position = Duration.zero;
      duration = tracks[index].duration ?? Duration.zero;
      buffering = true;
      _changed();
      await _audio.setAudioSources(sources, initialIndex: index);
      await _audio.setShuffleModeEnabled(shuffleEnabled);
      await _audio.setLoopMode(repeatMode);
      onTrackStarted?.call(tracks[index]);
      _play();
    });
  }

  Future<void> toggle() async {
    if (current == null) return;
    if (playing) {
      await _run(() => _audio.pause());
    } else {
      if (_audio.processingState == ProcessingState.completed) {
        await _run(() => _audio.seek(Duration.zero, index: currentIndex));
      }
      _play();
    }
  }

  Future<void> next() => _run(() async {
    if (_audio.hasNext) await _audio.seekToNext();
  });

  Future<void> previous() => _run(() async {
    if (position > const Duration(seconds: 3) || !_audio.hasPrevious) {
      await _audio.seek(Duration.zero);
    } else {
      await _audio.seekToPrevious();
    }
  });

  Future<void> seek(Duration value) => _run(() => _audio.seek(value));

  Future<void> toggleShuffle() => _run(() async {
    final enabled = !shuffleEnabled;
    if (enabled) await _audio.shuffle();
    await _audio.setShuffleModeEnabled(enabled);
    shuffleEnabled = enabled;
  });

  Future<void> cycleRepeat() => _run(() async {
    final next = switch (repeatMode) {
      LoopMode.off => LoopMode.all,
      LoopMode.all => LoopMode.one,
      LoopMode.one => LoopMode.off,
    };
    await _audio.setLoopMode(next);
    repeatMode = next;
  });

  Future<void> jumpTo(int index) => _run(() async {
    if (index < 0 || index >= _queue.length) return;
    await _audio.seek(Duration.zero, index: index);
    _play();
  });

  Future<void> moveQueueItem(int oldIndex, int newIndex) => _run(() async {
    if (oldIndex < 0 ||
        oldIndex >= _queue.length ||
        newIndex < 0 ||
        newIndex >= _queue.length) {
      return;
    }
    final previous = List<LibraryTrack>.of(_queue);
    final item = _queue.removeAt(oldIndex);
    _queue.insert(newIndex, item);
    try {
      await _audio.moveAudioSource(oldIndex, newIndex);
    } catch (_) {
      _queue = previous;
      rethrow;
    }
  });

  Future<void> removeQueueItem(int index) => _run(() async {
    if (index < 0 || index >= _queue.length) return;
    if (_queue.length == 1) {
      await _audio.stop();
      await _audio.removeAudioSourceAt(index);
      _queue.clear();
      current = null;
      position = Duration.zero;
      duration = Duration.zero;
      playing = false;
      setSleepTimer(null);
      return;
    }
    final previous = List<LibraryTrack>.of(_queue);
    _queue.removeAt(index);
    try {
      await _audio.removeAudioSourceAt(index);
    } catch (_) {
      _queue = previous;
      rethrow;
    }
    final activeIndex = _audio.currentIndex;
    if (activeIndex != null && activeIndex < _queue.length) {
      current = _queue[activeIndex];
    }
  });

  void setSleepTimer(Duration? value) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    sleepUntil = value == null ? null : DateTime.now().add(value);
    if (value != null) {
      _sleepTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!DateTime.now().isBefore(sleepUntil!)) {
          _sleepTimer?.cancel();
          _sleepTimer = null;
          sleepUntil = null;
          if (_player != null) unawaited(_run(() => _audio.pause()));
        }
        _changed();
      });
    }
    _changed();
  }

  Future<void> stop() async {
    if (_player != null) await _run(() => _audio.stop());
    playing = false;
    _changed();
  }

  @override
  void dispose() {
    _disposed = true;
    _sleepTimer?.cancel();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    if (_player != null) unawaited(_player!.dispose());
    super.dispose();
  }
}
