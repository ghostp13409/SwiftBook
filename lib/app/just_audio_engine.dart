import 'dart:async';

import 'package:just_audio/just_audio.dart';

import '../core/playback/audio_engine.dart';

/// [AudioEngine] on top of just_audio (ExoPlayer on Android). A book's
/// files play as one gapless playlist.
class JustAudioEngine implements AudioEngine {
  JustAudioEngine() {
    _subs.add(
      _player.currentIndexStream.listen((i) {
        if (i != null && i != _lastIndex) {
          final first = _lastIndex == null;
          _lastIndex = i;
          if (!first) _events.add(const EngineEvent(EngineEventKind.indexChanged));
        }
      }),
    );
    _subs.add(_player.playingStream.listen((_) => _events.add(const EngineEvent(EngineEventKind.playingChanged))));
    _subs.add(
      _player.processingStateStream.listen((s) {
        if (s == ProcessingState.completed) {
          _events.add(const EngineEvent(EngineEventKind.completed));
          // just_audio stays "playing" at the end; stop so the UI shows paused.
          _player.pause();
        }
      }),
    );
    _subs.add(
      _player.playbackEventStream.listen(
        (_) {},
        onError: (Object e, StackTrace _) {
          _events.add(EngineEvent(EngineEventKind.error, e.toString()));
        },
      ),
    );
  }

  final _player = AudioPlayer(handleInterruptions: true, handleAudioSessionActivation: true);
  final _events = StreamController<EngineEvent>.broadcast();
  final _subs = <StreamSubscription<Object?>>[];
  int? _lastIndex;

  AudioPlayer get player => _player;

  @override
  Future<void> load(List<String> paths, {required int index, required Duration position}) async {
    _lastIndex = null;
    await _player.setAudioSources(
      [for (final p in paths) AudioSource.file(p)],
      initialIndex: index,
      initialPosition: position,
      preload: true,
    );
  }

  @override
  Future<void> play() async {
    // just_audio's play() completes only when playback stops; don't wait on it.
    unawaited(_player.play());
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(int index, Duration position) => _player.seek(position, index: index);

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume.clamp(0.0, 1.0));

  @override
  int get index => _player.currentIndex ?? 0;

  @override
  Duration get position => _player.position;

  @override
  bool get playing => _player.playing && _player.processingState != ProcessingState.completed;

  @override
  Stream<EngineEvent> get events => _events.stream;

  @override
  Stream<Duration> get positions => _player.createPositionStream(
    minPeriod: const Duration(milliseconds: 250),
    maxPeriod: const Duration(milliseconds: 500),
  );

  @override
  Future<void> dispose() async {
    for (final s in _subs) {
      await s.cancel();
    }
    await _player.dispose();
  }
}
