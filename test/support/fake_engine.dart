import 'dart:async';

import 'package:swiftbook/core/playback/audio_engine.dart';

/// An engine whose clock only moves when a test calls [advance].
class FakeEngine implements AudioEngine {
  FakeEngine(this.durations);

  /// Length of each file of the loaded book.
  List<Duration> durations;
  List<String> loaded = [];
  int _index = 0;
  Duration _position = Duration.zero;
  bool _playing = false;
  double speed = 1.0;
  double volume = 1.0;
  final calls = <String>[];
  final _events = StreamController<EngineEvent>.broadcast();
  final _positions = StreamController<Duration>.broadcast();

  @override
  int get index => _index;
  @override
  Duration get position => _position;
  @override
  bool get playing => _playing;
  @override
  Stream<EngineEvent> get events => _events.stream;
  @override
  Stream<Duration> get positions => _positions.stream;

  @override
  Future<void> load(List<String> paths, {required int index, required Duration position}) async {
    loaded = paths;
    _index = index;
    _position = position;
    calls.add('load $index ${position.inSeconds}');
  }

  @override
  Future<void> play() async {
    _playing = true;
    calls.add('play');
    _events.add(const EngineEvent(EngineEventKind.playingChanged));
  }

  @override
  Future<void> pause() async {
    _playing = false;
    calls.add('pause');
    _events.add(const EngineEvent(EngineEventKind.playingChanged));
  }

  @override
  Future<void> seek(int index, Duration position) async {
    final changed = index != _index;
    _index = index;
    _position = position;
    calls.add('seek $index ${position.inSeconds}');
    if (changed) _events.add(const EngineEvent(EngineEventKind.indexChanged));
  }

  @override
  Future<void> setSpeed(double s) async => speed = s;

  @override
  Future<void> setVolume(double v) async => volume = v;

  @override
  Future<void> dispose() async {}

  /// Plays for [d] of book time: moves to the next file at a file's end and
  /// stops at the end of the book.
  void advance(Duration d) {
    if (!_playing) return;
    var left = d;
    while (left > Duration.zero) {
      final remain = durations[_index] - _position;
      if (left < remain) {
        _position += left;
        left = Duration.zero;
      } else {
        left -= remain;
        if (_index + 1 < durations.length) {
          _index++;
          _position = Duration.zero;
          _events.add(const EngineEvent(EngineEventKind.indexChanged));
        } else {
          _position = durations[_index];
          _playing = false;
          _events.add(const EngineEvent(EngineEventKind.completed));
          _events.add(const EngineEvent(EngineEventKind.playingChanged));
          left = Duration.zero;
        }
      }
    }
    _positions.add(_position);
  }
}
