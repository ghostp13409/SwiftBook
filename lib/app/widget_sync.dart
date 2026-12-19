import 'dart:async';

import 'package:home_widget/home_widget.dart';

import '../core/playback/widget_snapshot.dart';
import '../core/settings.dart';
import 'app_model.dart';
import 'covers.dart';

/// Keeps the home-screen widgets in step with playback.
///
/// Book, chapter and play/pause changes go out at once; the progress bar
/// and times at most every [progressEvery].
class WidgetSync {
  WidgetSync(this.model);

  static const progressEvery = Duration(seconds: 10);
  static const _providers = [
    'io.github.ghostp13409.swiftbook.SwiftBookWidget',
    'io.github.ghostp13409.swiftbook.SwiftBookWidgetSmall',
  ];

  final AppModel model;
  WidgetSnapshot? _shown;
  DateTime _lastPush = DateTime.fromMillisecondsSinceEpoch(0);
  String _coverFor = '';
  String _cover = '';
  bool _busy = false;
  bool _again = false;

  void start() {
    model.controller.addListener(_tick);
    model.addListener(_tick);
    _tick();
  }

  WidgetSnapshot _snapshot() {
    final s = model.settings;
    final accent = s.accent;
    final onAccent = (accent >> 16 & 0xFF) * 0.299 + (accent >> 8 & 0xFF) * 0.587 + (accent & 0xFF) * 0.114 > 150
        ? 0xFF111317
        : 0xFFFFFFFF;
    final systemAccent = s.style == AppStyle.materialYou && s.wallpaperColors;
    final c = model.controller;
    final book = c.book;
    final tl = c.timeline;
    if (book == null || tl == null) {
      return WidgetSnapshot.empty(
        accent: accent,
        onAccent: onAccent,
        systemAccent: systemAccent,
        skipBackSeconds: s.skipBack.inSeconds,
        skipForwardSeconds: s.skipForward.inSeconds,
      );
    }
    final ch = c.chapterIndex;
    return WidgetSnapshot.book(
      title: book.title,
      chapterIndex: ch,
      chapterTitle: ch >= 0 ? tl.chapters[ch].title : '',
      position: c.position,
      total: tl.total,
      speed: c.speed,
      playing: c.playing,
      coverPath: _coverFor == CoverCache.keyOf(book) ? _cover : '',
      skipBackSeconds: s.skipBack.inSeconds,
      skipForwardSeconds: s.skipForward.inSeconds,
      accent: accent,
      onAccent: onAccent,
      systemAccent: systemAccent,
    );
  }

  Future<void> _tick() async {
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    try {
      do {
        _again = false;
        final book = model.controller.book;
        if (book != null && _coverFor != CoverCache.keyOf(book)) {
          _cover = await model.covers.coverFile(book) ?? '';
          _coverFor = CoverCache.keyOf(book);
        }
        final next = _snapshot();
        final change = next.changeFrom(_shown);
        final due = DateTime.now().difference(_lastPush) >= progressEvery;
        if (change == WidgetChange.now || (change == WidgetChange.progress && due)) {
          await _push(next);
        }
      } while (_again);
    } catch (_) {
      // A widget that misses one update is fine; playback must never stop for it.
    } finally {
      _busy = false;
    }
  }

  Future<void> _push(WidgetSnapshot s) async {
    for (final e in s.toData().entries) {
      await HomeWidget.saveWidgetData(e.key, e.value);
    }
    for (final p in _providers) {
      await HomeWidget.updateWidget(qualifiedAndroidName: p);
    }
    _shown = s;
    _lastPush = DateTime.now();
  }
}
