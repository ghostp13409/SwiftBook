import '../format.dart';

/// How a new snapshot differs from the one the widget is showing.
enum WidgetChange {
  /// Same as before: nothing to send.
  none,

  /// Only the progress bar or times moved: send when convenient.
  progress,

  /// Book, chapter, play state, cover or settings changed: send now.
  now,
}

/// Everything the home-screen widget shows, as plain values it can read.
class WidgetSnapshot {
  WidgetSnapshot._({
    required this.hasBook,
    required this.title,
    required this.chapter,
    required this.progress,
    required this.elapsed,
    required this.left,
    required this.playing,
    required this.coverPath,
    required this.skipBackSeconds,
    required this.skipForwardSeconds,
    required this.accent,
    required this.onAccent,
    required this.systemAccent,
  });

  factory WidgetSnapshot.book({
    required String title,
    required int chapterIndex,
    required String chapterTitle,
    required Duration position,
    required Duration total,
    required double speed,
    required bool playing,
    required String coverPath,
    required int skipBackSeconds,
    required int skipForwardSeconds,
    required int accent,
    required int onAccent,
    required bool systemAccent,
  }) {
    final totalMs = total.inMilliseconds;
    final perMille = totalMs <= 0 ? 0 : (position.inMilliseconds * 1000 / totalMs).round().clamp(0, 1000);
    final remaining = total - position;
    final left = Duration(milliseconds: (remaining.inMilliseconds / (speed <= 0 ? 1 : speed)).round());
    return WidgetSnapshot._(
      hasBook: true,
      title: title,
      chapter: chapterIndex >= 0 ? '${chapterIndex + 1} · $chapterTitle' : '',
      progress: perMille,
      elapsed: words(position),
      left: '${words(left.isNegative ? Duration.zero : left)} left',
      playing: playing,
      coverPath: coverPath,
      skipBackSeconds: skipBackSeconds,
      skipForwardSeconds: skipForwardSeconds,
      accent: accent,
      onAccent: onAccent,
      systemAccent: systemAccent,
    );
  }

  factory WidgetSnapshot.empty({
    required int accent,
    required int onAccent,
    required bool systemAccent,
    required int skipBackSeconds,
    required int skipForwardSeconds,
  }) =>
      WidgetSnapshot._(
        hasBook: false,
        title: 'SwiftBook',
        chapter: 'Pick a book to start listening',
        progress: 0,
        elapsed: '',
        left: '',
        playing: false,
        coverPath: '',
        skipBackSeconds: skipBackSeconds,
        skipForwardSeconds: skipForwardSeconds,
        accent: accent,
        onAccent: onAccent,
        systemAccent: systemAccent,
      );

  final bool hasBook;
  final String title;
  final String chapter;
  final int progress;
  final String elapsed;
  final String left;
  final bool playing;
  final String coverPath;
  final int skipBackSeconds;
  final int skipForwardSeconds;
  final int accent;
  final int onAccent;
  final bool systemAccent;

  Map<String, Object> toData() => {
        'sb_has_book': hasBook,
        'sb_title': title,
        'sb_chapter': chapter,
        'sb_progress': progress,
        'sb_elapsed': elapsed,
        'sb_left': left,
        'sb_playing': playing,
        'sb_cover': coverPath,
        'sb_skip_back': skipBackSeconds,
        'sb_skip_forward': skipForwardSeconds,
        'sb_accent': accent,
        'sb_on_accent': onAccent,
        'sb_system_accent': systemAccent,
      };

  WidgetChange changeFrom(WidgetSnapshot? before) {
    if (before == null) return WidgetChange.now;
    final structural = hasBook != before.hasBook ||
        title != before.title ||
        chapter != before.chapter ||
        playing != before.playing ||
        coverPath != before.coverPath ||
        skipBackSeconds != before.skipBackSeconds ||
        skipForwardSeconds != before.skipForwardSeconds ||
        accent != before.accent ||
        onAccent != before.onAccent ||
        systemAccent != before.systemAccent;
    if (structural) return WidgetChange.now;
    if (progress != before.progress || elapsed != before.elapsed || left != before.left) {
      return WidgetChange.progress;
    }
    return WidgetChange.none;
  }
}
