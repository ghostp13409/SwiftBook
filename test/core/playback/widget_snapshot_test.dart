import 'package:flutter_test/flutter_test.dart';
import 'package:swiftbook/core/playback/widget_snapshot.dart';

WidgetSnapshot snap({
  String title = 'The Long Way Home',
  int chapter = 13,
  String chapterTitle = 'The Crossing',
  Duration position = const Duration(hours: 4, minutes: 6),
  Duration total = const Duration(hours: 10, minutes: 48),
  double speed = 1.0,
  bool playing = true,
  String cover = '/c/1.img',
}) =>
    WidgetSnapshot.book(
      title: title,
      chapterIndex: chapter,
      chapterTitle: chapterTitle,
      position: position,
      total: total,
      speed: speed,
      playing: playing,
      coverPath: cover,
      skipBackSeconds: 30,
      skipForwardSeconds: 15,
      accent: 0xFFF2994A,
      onAccent: 0xFF1A1A1A,
      systemAccent: false,
    );

void main() {
  test('shows the chapter line, progress and times like the mockup', () {
    final d = snap().toData();
    expect(d['sb_title'], 'The Long Way Home');
    expect(d['sb_chapter'], '14 · The Crossing');
    expect(d['sb_progress'], 380); // per mille of the whole book
    expect(d['sb_elapsed'], '4 h 06 m');
    expect(d['sb_left'], '6 h 42 m left');
    expect(d['sb_playing'], true);
    expect(d['sb_cover'], '/c/1.img');
    expect(d['sb_skip_back'], 30);
    expect(d['sb_skip_forward'], 15);
    expect(d['sb_has_book'], true);
  });

  test('time left follows the speed', () {
    final d = snap(position: Duration.zero, total: const Duration(hours: 3), speed: 1.5).toData();
    expect(d['sb_left'], '2 h left');
  });

  test('a book without chapters shows no chapter line', () {
    expect(snap(chapter: -1).toData()['sb_chapter'], '');
  });

  test('empty state when no book is open', () {
    final d = WidgetSnapshot.empty(accent: 1, onAccent: 2, systemAccent: true, skipBackSeconds: 10, skipForwardSeconds: 30)
        .toData();
    expect(d['sb_has_book'], false);
    expect(d['sb_title'], 'SwiftBook');
    expect(d['sb_chapter'], 'Pick a book to start listening');
    expect(d['sb_playing'], false);
    expect(d['sb_progress'], 0);
    expect(d['sb_system_accent'], true);
  });

  test('values are never null, so the widget can always read them', () {
    final d = WidgetSnapshot.empty(accent: 1, onAccent: 2, systemAccent: false, skipBackSeconds: 10, skipForwardSeconds: 30)
        .toData();
    expect(d.values.every((v) => v is String || v is int || v is bool), isTrue);
  });

  group('change', () {
    test('first snapshot is pushed now', () {
      expect(snap().changeFrom(null), WidgetChange.now);
    });

    test('nothing changed', () {
      expect(snap().changeFrom(snap()), WidgetChange.none);
    });

    test('play/pause, chapter, book or cover change is pushed now', () {
      expect(snap(playing: false).changeFrom(snap()), WidgetChange.now);
      expect(snap(chapter: 14).changeFrom(snap()), WidgetChange.now);
      expect(snap(title: 'Other').changeFrom(snap()), WidgetChange.now);
      expect(snap(cover: '/c/2.img').changeFrom(snap()), WidgetChange.now);
    });

    test('only progress moving is pushed lazily', () {
      final later = snap(position: const Duration(hours: 4, minutes: 9));
      expect(later.changeFrom(snap()), WidgetChange.progress);
    });
  });
}
