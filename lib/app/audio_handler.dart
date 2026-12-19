import 'dart:async';

import 'package:audio_service/audio_service.dart';

import '../core/library/library_store.dart';
import '../core/playback/playback_controller.dart';
import 'covers.dart';

/// Connects the playback controller to Android's media session: the
/// notification, lock screen, Quick Settings media panel, Bluetooth and
/// headset buttons. The session shows the current chapter as its track,
/// so its seek bar covers the chapter rather than a 20-hour book.
class SwiftBookAudioHandler extends BaseAudioHandler with SeekHandler {
  SwiftBookAudioHandler(this.controller, this.covers) {
    controller.addListener(_sync);
  }

  final PlaybackController controller;
  final CoverCache covers;

  int? _lastBook;
  int _lastChapter = -2;
  bool? _lastPlaying;
  double? _lastSpeed;
  Duration _lastPos = Duration.zero;
  DateTime _lastAt = DateTime.now();

  Duration get _chapterStart {
    final tl = controller.timeline;
    final i = controller.chapterIndex;
    if (tl == null || i < 0) return Duration.zero;
    return tl.chapterBounds(i).$1;
  }

  void _sync() {
    final book = controller.book;
    if (book == null) return;
    final ch = controller.chapterIndex;
    if (book.id != _lastBook || ch != _lastChapter) {
      _lastBook = book.id;
      _lastChapter = ch;
      _pushMediaItem(book, ch);
    }
    final pos = controller.position - _chapterStart;
    final now = DateTime.now();
    final expected = _lastPlaying == true ? _lastPos + (now.difference(_lastAt) * (_lastSpeed ?? 1.0)) : _lastPos;
    final jumped = (pos - expected).abs() > const Duration(milliseconds: 1500);
    if (controller.playing != _lastPlaying || controller.speed != _lastSpeed || jumped) {
      _lastPlaying = controller.playing;
      _lastSpeed = controller.speed;
      _lastPos = pos;
      _lastAt = now;
      _pushState(pos);
    }
  }

  Future<void> _pushMediaItem(Book book, int ch) async {
    final tl = controller.timeline;
    String? chapterTitle;
    Duration? length;
    if (tl != null && ch >= 0) {
      chapterTitle = tl.chapters[ch].title;
      final (start, end) = tl.chapterBounds(ch);
      length = end - start;
    }
    final art = await covers.coverFile(book);
    final subtitle = [?chapterTitle, if (book.author != null) book.author!].join(' · ');
    mediaItem.add(
      MediaItem(
        id: '${book.id}',
        title: book.title,
        artist: subtitle,
        album: book.title,
        duration: length,
        artUri: art == null ? null : Uri.file(art),
        displayTitle: book.title,
        displaySubtitle: subtitle,
      ),
    );
    _pushState(controller.position - _chapterStart);
  }

  void _pushState(Duration pos) {
    final playing = controller.playing;
    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.skipToPrevious,
          MediaControl.rewind,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.fastForward,
          MediaControl.skipToNext,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
          MediaAction.setSpeed,
        },
        androidCompactActionIndices: const [1, 2, 3],
        processingState: AudioProcessingState.ready,
        playing: playing,
        updatePosition: pos < Duration.zero ? Duration.zero : pos,
        speed: controller.speed,
      ),
    );
  }

  @override
  Future<void> play() => controller.play();

  @override
  Future<void> pause() => controller.pause();

  @override
  Future<void> stop() async {
    await controller.pause();
    await super.stop();
  }

  @override
  Future<void> rewind() => controller.skipBack();

  @override
  Future<void> fastForward() => controller.skipForward();

  @override
  Future<void> skipToNext() => controller.nextChapter();

  @override
  Future<void> skipToPrevious() => controller.previousChapter();

  /// The system seek bar works within the current chapter.
  @override
  Future<void> seek(Duration position) => controller.seekTo(_chapterStart + position);

  @override
  Future<void> setSpeed(double speed) => controller.setSpeed(speed);

  @override
  Future<void> onTaskRemoved() async {
    controller.saveNow(reason: SaveReason.close);
    if (!controller.playing) await stop();
  }
}
