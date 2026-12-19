import 'dart:async';

/// The audio player as the playback controller sees it. The app uses a
/// just_audio implementation; tests use a fake.
abstract class AudioEngine {
  /// Loads [paths] as one playlist and moves to [index] / [position].
  Future<void> load(List<String> paths, {required int index, required Duration position});
  Future<void> play();
  Future<void> pause();
  Future<void> seek(int index, Duration position);
  Future<void> setSpeed(double speed);
  Future<void> setVolume(double volume);
  Future<void> dispose();

  int get index;
  Duration get position;
  bool get playing;

  /// Fires when the file changes, playing starts/stops, or the end is reached.
  Stream<EngineEvent> get events;

  /// Position updates while playing (a few times a second).
  Stream<Duration> get positions;
}

enum EngineEventKind { indexChanged, playingChanged, completed, error }

class EngineEvent {
  const EngineEvent(this.kind, [this.message]);
  final EngineEventKind kind;
  final String? message;
}
