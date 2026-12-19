import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftbook/core/library/book_detector.dart';
import 'package:swiftbook/core/library/library_store.dart';
import 'package:swiftbook/core/playback/playback_controller.dart';
import 'package:swiftbook/core/settings.dart';

import '../../support/fake_engine.dart';

Duration s(int x) => Duration(seconds: x);

/// Book: two files (100 s, 200 s); chapters One (0), Two (100), Three (220).
BookDraft firstDraft() => BookDraft()
    ..path = '/b/Book'
    ..title = 'Book'
    ..fingerprint = 'fp'
    ..files = [BookFile('/b/Book/1.mp3', 1, s(100)), BookFile('/b/Book/2.mp3', 2, s(200))]
    ..chapters = [
      BookChapter(title: 'One', start: s(0), fileIndex: 0, startInFile: s(0)),
      BookChapter(title: 'Two', start: s(100), fileIndex: 1, startInFile: s(0)),
      BookChapter(title: 'Three', start: s(220), fileIndex: 1, startInFile: s(120)),
    ]
    ..duration = s(300);

int addBook(LibraryStore store) {
  store.syncScan('/b', [firstDraft()]);
  return store.books().single.id;
}

void main() {
  late LibraryStore store;
  late FakeEngine engine;
  late Settings settings;
  late DateTime now;
  late PlaybackController c;
  late int id;

  setUp(() {
    store = LibraryStore.inMemory();
    engine = FakeEngine([s(100), s(200)]);
    settings = Settings()..rewindOnResume = Duration.zero;
    now = DateTime(2026, 12, 19, 20);
    id = addBook(store);
  });
  tearDown(() => store.close());

  void run(void Function(FakeAsync a) body) => fakeAsync((a) {
        // Built inside the fake clock so timers started from its listeners are fake too.
        c = PlaybackController(store: store, engine: engine, settings: () => settings, clock: () => now);
        body(a);
        a.flushMicrotasks();
      });

  /// Plays for [d], letting timers fire along the way.
  void play(FakeAsync a, Duration d) {
    a.flushMicrotasks();
    for (var i = 0; i < d.inSeconds; i++) {
      engine.advance(s(1));
      now = now.add(s(1));
      a.elapse(s(1));
    }
  }

  test('opens a book where it was left', () => run((a) {
        store.saveProgress(id, fileIndex: 1, positionInFile: s(50));
        c.open(id);
        a.flushMicrotasks();
        expect(engine.calls.first, 'load 1 50');
        expect(c.position, s(150));
        expect(c.chapterIndex, 1);
      }));

  test('opens a new book at the start', () => run((a) {
        c.open(id);
        a.flushMicrotasks();
        expect(engine.calls.first, 'load 0 0');
      }));

  test('saves every 5 seconds while playing', () => run((a) {
        c.open(id);
        a.flushMicrotasks();
        c.play();
        play(a, s(12));
        expect(store.progress(id)!.position, s(10));
        expect(store.history(id), isEmpty);
      }));

  test('pause saves at once and records it in history', () => run((a) {
        c.open(id);
        a.flushMicrotasks();
        c.play();
        play(a, s(7));
        c.pause();
        a.flushMicrotasks();
        expect(store.progress(id)!.position, s(7));
        expect(store.history(id).single.reason, SaveReason.pause);
      }));

  test('moving into the next file saves straight away', () => run((a) {
        store.saveProgress(id, fileIndex: 0, positionInFile: s(98));
        c.open(id);
        a.flushMicrotasks();
        c.play();
        a.flushMicrotasks();
        engine.advance(s(3));
        a.flushMicrotasks();
        final p = store.progress(id)!;
        expect(p.fileIndex, 1);
        expect(p.positionInFile, lessThan(PlaybackController.saveEvery));
      }));

  test('skip back uses the setting and crosses into the previous file', () => run((a) {
        settings.skipBack = s(30);
        store.saveProgress(id, fileIndex: 1, positionInFile: s(10));
        c.open(id);
        a.flushMicrotasks();
        c.skipBack();
        a.flushMicrotasks();
        expect(engine.calls.last, 'seek 0 80');
        expect(store.progress(id)!.position, s(80));
      }));

  test('skip forward uses its own setting', () => run((a) {
        settings.skipForward = s(45);
        c.open(id);
        a.flushMicrotasks();
        c.skipForward();
        a.flushMicrotasks();
        expect(c.position, s(45));
      }));

  test('next chapter seeks to it and records a history entry', () => run((a) {
        c.open(id);
        a.flushMicrotasks();
        c.nextChapter();
        a.flushMicrotasks();
        expect(engine.calls.last, 'seek 1 0');
        expect(store.history(id).first.reason, SaveReason.chapter);
      }));

  test('previous chapter restarts the chapter, then goes back one', () => run((a) {
        store.saveProgress(id, fileIndex: 1, positionInFile: s(150)); // in Three, 30 s in
        c.open(id);
        a.flushMicrotasks();
        c.previousChapter();
        a.flushMicrotasks();
        expect(c.position, s(220));
        c.previousChapter();
        a.flushMicrotasks();
        expect(c.position, s(100));
      }));

  test('jumping to a chapter from the list', () => run((a) {
        c.open(id);
        a.flushMicrotasks();
        c.jumpToChapter(2);
        a.flushMicrotasks();
        expect(engine.calls.last, 'seek 1 120');
        expect(store.history(id).first.reason, SaveReason.jump);
      }));

  test('sleep timer pauses after the time and saves with reason sleep', () => run((a) {
        settings.sleepFadeOut = false;
        c.open(id);
        a.flushMicrotasks();
        c.play();
        c.startSleepTimer(s(20));
        play(a, s(21));
        expect(engine.playing, isFalse);
        expect(store.history(id).first.reason, SaveReason.sleep);
        expect(c.sleepRemaining, isNull);
      }));

  test('sleep timer fades the volume out over the last 10 seconds and restores it', () => run((a) {
        settings.sleepFadeOut = true;
        c.open(id);
        a.flushMicrotasks();
        c.play();
        c.startSleepTimer(s(20));
        play(a, s(15));
        expect(engine.volume, lessThan(1.0));
        play(a, s(6));
        expect(engine.playing, isFalse);
        expect(engine.volume, 1.0);
      }));

  test('extending the sleep timer adds time', () => run((a) {
        c.open(id);
        a.flushMicrotasks();
        c.play();
        c.startSleepTimer(s(20));
        play(a, s(10));
        c.extendSleep(s(60));
        expect(c.sleepRemaining, s(70));
      }));

  test('sleep at end of chapter pauses at the chapter boundary', () => run((a) {
        store.saveProgress(id, fileIndex: 0, positionInFile: s(90));
        c.open(id);
        a.flushMicrotasks();
        c.play();
        c.sleepAtEndOfChapter();
        play(a, s(12));
        expect(engine.playing, isFalse);
        expect(store.progress(id)!.position.inSeconds, inInclusiveRange(100, 101));
      }));

  test('reaching the end marks the book finished', () => run((a) {
        store.saveProgress(id, fileIndex: 1, positionInFile: s(195));
        c.open(id);
        a.flushMicrotasks();
        c.play();
        play(a, s(10));
        expect(store.book(id)!.finishedAt, isNotNull);
      }));

  test('resuming after a long pause rewinds by the setting', () => run((a) {
        settings.rewindOnResume = s(5);
        store.saveProgress(id, fileIndex: 0, positionInFile: s(50));
        c.open(id);
        a.flushMicrotasks();
        c.play();
        a.flushMicrotasks();
        c.pause();
        a.flushMicrotasks();
        now = now.add(const Duration(minutes: 2));
        c.play();
        a.flushMicrotasks();
        expect(c.position, s(45));
      }));

  test('opening another book saves the first one', () => run((a) {
        final d = BookDraft()
          ..path = '/b/Other'
          ..title = 'Other'
          ..fingerprint = 'fp2'
          ..files = [BookFile('/b/Other/1.mp3', 9, s(100))]
          ..duration = s(100);
        store.syncScan('/b', [firstDraft(), d]);
        final other = store.books().firstWhere((b) => b.title == 'Other').id;
        c.open(id);
        a.flushMicrotasks();
        c.play();
        play(a, s(3));
        c.open(other);
        a.flushMicrotasks();
        expect(store.progress(id)!.position, s(3));
        expect(store.history(id).first.reason, SaveReason.close);
      }));

  test('speed is applied from settings and can be changed', () => run((a) {
        settings.speed = 1.5;
        c.open(id);
        a.flushMicrotasks();
        expect(engine.speed, 1.5);
        c.setSpeed(2.0);
        a.flushMicrotasks();
        expect(engine.speed, 2.0);
        expect(c.speed, 2.0);
      }));

  test('a pause from outside (headphones unplugged, a call) saves with history', () => run((a) {
        c.open(id);
        a.flushMicrotasks();
        c.play();
        play(a, s(8));
        engine.pause(); // not through the controller
        a.flushMicrotasks();
        expect(store.progress(id)!.position, s(8));
        expect(store.history(id).single.reason, SaveReason.pause);
      }));

  test('a resume from outside (after a call) restarts the 5-second saves', () => run((a) {
        c.open(id);
        a.flushMicrotasks();
        engine.play(); // not through the controller
        play(a, s(6));
        expect(store.progress(id)!.position, s(5));
      }));
}
