import 'dart:async';

import 'package:flutter/foundation.dart';

import '../library/library_store.dart';
import '../settings.dart';
import 'audio_engine.dart';
import 'book_timeline.dart';

/// Plays one book at a time and makes sure its place is never lost.
///
/// Saving rules:
/// - every 5 seconds while playing;
/// - at once when the file changes, on pause, on any jump, on sleep, when
///   another book is opened, and when the app asks ([saveNow]);
/// - before a jump (seek, chapter, history), the spot being left is put in
///   the book's history, so an accidental jump can be undone.
class PlaybackController extends ChangeNotifier {
  PlaybackController({
    required this.store,
    required this.engine,
    required Settings Function() settings,
    DateTime Function()? clock,
  }) : _settings = settings, // ignore: prefer_initializing_formals
       _clock = clock ?? DateTime.now {
    _subs.add(engine.events.listen(_onEvent));
    _subs.add(engine.positions.listen((_) => _onPosition()));
  }

  final LibraryStore store;
  final AudioEngine engine;
  final Settings Function() _settings;
  final DateTime Function() _clock;
  final _subs = <StreamSubscription<Object?>>[];

  static const saveEvery = Duration(seconds: 5);
  static const rewindAfterPauseOf = Duration(seconds: 10);
  static const fadeLength = Duration(seconds: 10);

  Book? _book;
  BookTimeline? _timeline;
  double _speed = 1.0;
  DateTime? _pausedAt;
  Timer? _saveTimer;

  Duration? _sleepLeft;
  int? _sleepChapter;
  Timer? _sleepTimer;

  Book? get book => _book;
  BookTimeline? get timeline => _timeline;
  bool get playing => engine.playing;
  double get speed => _speed;

  /// Position in the whole book.
  Duration get position => _timeline?.toBook(engine.index, engine.position) ?? Duration.zero;

  int get chapterIndex => _timeline?.chapterAt(position) ?? -1;

  /// Time left on the sleep timer, or null when it is off. In end-of-chapter
  /// mode this is the time to the end of the chapter at the current speed.
  Duration? get sleepRemaining {
    if (_sleepChapter != null && _timeline != null) {
      final (_, end) = _timeline!.chapterBounds(_sleepChapter!);
      return (end - position) * (1 / _speed);
    }
    return _sleepLeft;
  }

  bool get sleepAtChapterEnd => _sleepChapter != null;

  // ---------------------------------------------------------------- open

  Future<void> open(int bookId, {bool autoplay = false}) async {
    if (_book != null) {
      if (_book!.id == bookId) {
        if (autoplay) await play();
        return;
      }
      _save(SaveReason.close);
      _stopSaveTimer();
      await engine.pause();
      cancelSleep();
    }
    final b = store.book(bookId);
    if (b == null || b.files.isEmpty) return;
    _book = b;
    _timeline = BookTimeline(files: [for (final f in b.files) f.duration], chapters: b.chapters);
    final p = store.progress(bookId);
    await engine.load(
      [for (final f in b.files) f.path],
      index: p?.fileIndex ?? 0,
      position: p?.positionInFile ?? Duration.zero,
    );
    _speed = _settings().speed;
    await engine.setSpeed(_speed);
    await engine.setVolume(1.0);
    _pausedAt = null;
    notifyListeners();
    if (autoplay) await play();
  }

  /// Reloads the open book's details (after a rescan) without moving.
  void refreshBook() {
    if (_book == null) return;
    final b = store.book(_book!.id);
    if (b == null) return;
    _book = b;
    notifyListeners();
  }

  // ------------------------------------------------------------ controls

  Future<void> play() async {
    if (_book == null) return;
    final rewind = _settings().rewindOnResume;
    if (_pausedAt != null && rewind > Duration.zero && _clock().difference(_pausedAt!) >= rewindAfterPauseOf) {
      await _seekQuietly(_timeline!.skip(position, -rewind));
    }
    _pausedAt = null;
    await engine.setVolume(1.0);
    _startSaveTimer();
    await engine.play();
    notifyListeners();
  }

  Future<void> pause({SaveReason reason = SaveReason.pause}) async {
    if (_book == null) return;
    _stopSaveTimer(); // before the engine reports the pause, so it is not taken as an outside pause
    await engine.pause();
    _pausedAt = _clock();
    _save(reason);
    notifyListeners();
  }

  Future<void> toggle() => engine.playing ? pause() : play();

  /// Moves to [target] in the whole book (from the scrubber).
  Future<void> seekTo(Duration target, {SaveReason reason = SaveReason.seek}) async {
    if (_book == null) return;
    _save(reason); // remember the spot being left
    await _seekQuietly(target);
  }

  Future<void> skipBack() async {
    if (_timeline == null) return;
    await _seekQuietly(_timeline!.skip(position, -_settings().skipBack));
  }

  Future<void> skipForward() async {
    if (_timeline == null) return;
    await _seekQuietly(_timeline!.skip(position, _settings().skipForward));
  }

  Future<void> nextChapter() async {
    final t = _timeline?.nextChapter(position);
    if (t != null) await seekTo(t, reason: SaveReason.chapter);
  }

  Future<void> previousChapter() async {
    final t = _timeline?.previousChapter(position);
    if (t != null) await seekTo(t, reason: SaveReason.chapter);
  }

  Future<void> jumpToChapter(int index) async {
    final tl = _timeline;
    if (tl == null || index < 0 || index >= tl.chapterCount) return;
    await seekTo(tl.chapters[index].start, reason: SaveReason.jump);
  }

  Future<void> jumpTo(int fileIndex, Duration positionInFile) async {
    final tl = _timeline;
    if (tl == null) return;
    await seekTo(tl.toBook(fileIndex, positionInFile), reason: SaveReason.jump);
  }

  Future<void> setSpeed(double speed) async {
    _speed = speed.clamp(0.5, 3.0);
    await engine.setSpeed(_speed);
    notifyListeners();
  }

  /// Saves the current place now (e.g. when the app goes to the background).
  void saveNow({SaveReason? reason}) => _save(reason);

  // ---------------------------------------------------------- sleep timer

  void startSleepTimer(Duration length) {
    cancelSleep();
    _sleepLeft = length;
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (_) => _sleepTick());
    notifyListeners();
  }

  void sleepAtEndOfChapter() {
    cancelSleep();
    _sleepChapter = chapterIndex < 0 ? null : chapterIndex;
    notifyListeners();
  }

  void extendSleep([Duration by = const Duration(minutes: 5)]) {
    if (_sleepLeft == null) return;
    _sleepLeft = _sleepLeft! + by;
    engine.setVolume(1.0);
    notifyListeners();
  }

  void cancelSleep() {
    final wasOn = _sleepLeft != null || _sleepChapter != null;
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepLeft = null;
    _sleepChapter = null;
    if (wasOn) engine.setVolume(1.0);
  }

  void _sleepTick() {
    if (_sleepLeft == null || !engine.playing) return;
    _sleepLeft = _sleepLeft! - const Duration(seconds: 1);
    final left = _sleepLeft!;
    if (left <= Duration.zero) {
      cancelSleep();
      pause(reason: SaveReason.sleep);
      return;
    }
    if (_settings().sleepFadeOut && left < fadeLength) {
      engine.setVolume(left.inMilliseconds / fadeLength.inMilliseconds);
    }
    notifyListeners();
  }

  void _checkChapterSleep() {
    final ch = _sleepChapter;
    if (ch == null || _timeline == null || !engine.playing) return;
    if (chapterIndex != ch) {
      final (_, end) = _timeline!.chapterBounds(ch);
      cancelSleep();
      pause(reason: SaveReason.sleep).then((_) => _seekQuietly(end));
    }
  }

  // --------------------------------------------------------------- engine

  void _onEvent(EngineEvent e) {
    switch (e.kind) {
      case EngineEventKind.indexChanged:
        _save(null);
        _checkChapterSleep();
      case EngineEventKind.completed:
        _stopSaveTimer();
        if (_book != null) store.setFinished(_book!.id, true, at: _clock());
        _save(SaveReason.pause);
        cancelSleep();
      case EngineEventKind.playingChanged:
        if (!engine.playing && _saveTimer != null) {
          // Paused from outside: headphones unplugged, a call, another app.
          _stopSaveTimer();
          _pausedAt = _clock();
          _save(SaveReason.pause);
        } else if (engine.playing && _saveTimer == null && _book != null) {
          _startSaveTimer(); // resumed from outside, e.g. after a call
        }
      case EngineEventKind.error:
        _save(SaveReason.pause);
    }
    notifyListeners();
  }

  void _onPosition() {
    _checkChapterSleep();
    notifyListeners();
  }

  Future<void> _seekQuietly(Duration target) async {
    final tl = _timeline;
    if (tl == null) return;
    final (i, inFile) = tl.toFile(target);
    await engine.seek(i, inFile);
    _save(null);
    notifyListeners();
  }

  void _save(SaveReason? reason) {
    final b = _book;
    if (b == null) return;
    store.saveProgress(b.id, fileIndex: engine.index, positionInFile: engine.position, reason: reason, at: _clock());
  }

  void _startSaveTimer() {
    _saveTimer?.cancel();
    _saveTimer = Timer.periodic(saveEvery, (_) {
      if (engine.playing) _save(null);
    });
  }

  void _stopSaveTimer() {
    _saveTimer?.cancel();
    _saveTimer = null;
  }

  @override
  void dispose() {
    _save(SaveReason.close);
    _stopSaveTimer();
    cancelSleep();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}
