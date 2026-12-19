import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../core/library/library_store.dart';
import 'book_actions.dart';
import 'common.dart';
import 'theme.dart';

/// The full player. Shown as a panel by the home shell; [onCollapse] closes it.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, this.onCollapse});
  final VoidCallback? onCollapse;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  double? _drag; // seconds into the slider's range while it is held
  String? _flash; // "+30 s" shown over the cover after a swipe
  Timer? _flashTimer;

  @override
  void dispose() {
    _flashTimer?.cancel();
    super.dispose();
  }

  void _showFlash(String text) {
    _flashTimer?.cancel();
    setState(() => _flash = text);
    _flashTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _flash = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    final c = m.controller;
    final t = SbTokens.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final book = c.book;
        final tl = c.timeline;
        if (book == null || tl == null) return const SizedBox.shrink();
        final s = m.settings;
        final pos = c.position;
        final ch = c.chapterIndex;
        final hasChapters = book.chapters.length >= 2 && ch >= 0;
        // With chapters the slider covers the chapter; without, the whole book.
        final (rStart, rEnd) = hasChapters ? tl.chapterBounds(ch) : (Duration.zero, tl.total);
        final rLen = rEnd - rStart;
        final inRange = pos - rStart;
        final shown = _drag != null ? Duration(milliseconds: (_drag! * 1000).round()) : inRange;
        final left = (tl.total - pos) * (1 / c.speed);
        final pct = tl.total.inMilliseconds == 0 ? 0 : (pos.inMilliseconds * 100 / tl.total.inMilliseconds).floor();
        final byLine = [
          if (book.author != null) book.author!,
          if (book.narrator != null && book.narrator != book.author) 'read by ${book.narrator}',
        ].join(' · ');

        return Stack(
          fit: StackFit.expand,
          children: [
            // Soft cover colours behind everything: a ~20 px decode stretched to full
            // screen looks blurred but costs nothing per frame (a live blur missed
            // the 8.3 ms budget at 120 Hz).
            CoverImage(book: book, showTitle: false, radius: 0, decodeWidth: 20, filterQuality: FilterQuality.high),
            // The wash on top also fades the cover (cheaper than an opacity layer).
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    for (final a in const [0.35, 0.75, 0.95])
                      scheme.surface.withValues(
                        alpha: 1 - (1 - a) * (theme.brightness == Brightness.dark ? 0.55 : 0.45),
                      ),
                  ],
                  stops: const [0, 0.5, 1],
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  // Top bar: close, where you are in the book, options.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Close player',
                          iconSize: 30,
                          icon: const Icon(Icons.keyboard_arrow_down_rounded),
                          onPressed: widget.onCollapse,
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              Container(
                                width: 36,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: t.muted.withValues(alpha: 0.4),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                hasChapters ? '' : '$pct% · ${words(left)} left',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12.5, color: t.muted, fontWeight: FontWeight.w500),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Book options',
                          icon: const Icon(Icons.more_horiz_rounded),
                          onPressed: () => showBookActions(context, book),
                        ),
                      ],
                    ),
                  ),
                  // The cover takes whatever height is left, so nothing ever overflows.
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(32, 12, 32, 20),
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: GestureDetector(
                            // Swipe the cover left or right to skip forward or back.
                            onHorizontalDragEnd: (d) {
                              final v = d.primaryVelocity ?? 0;
                              if (v > 300) {
                                c.skipBack();
                                _showFlash('−${s.skipBack.inSeconds} s');
                              }
                              if (v < -300) {
                                c.skipForward();
                                _showFlash('+${s.skipForward.inSeconds} s');
                              }
                            },
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(t.coverRadius + 8),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.35),
                                        blurRadius: 40,
                                        offset: const Offset(0, 18),
                                      ),
                                    ],
                                  ),
                                  child: CoverImage(book: book, radius: t.coverRadius + 8),
                                ),
                                Center(
                                  child: AnimatedOpacity(
                                    opacity: _flash == null ? 0 : 1,
                                    duration: const Duration(milliseconds: 160),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.6),
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                      child: Text(
                                        _flash ?? '',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 20,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          book.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                        ),
                        if (byLine.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            byLine,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: t.muted, fontSize: 14.5),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (hasChapters)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Material(
                        color: scheme.onSurface.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => showChapters(context),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                            child: Row(
                              children: [
                                Icon(Icons.segment_rounded, size: 18, color: t.accent),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    tl.chapters[ch].title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${ch + 1} of ${tl.chapterCount}',
                                  style: TextStyle(color: t.muted, fontSize: 12.5),
                                ),
                                Icon(Icons.chevron_right_rounded, color: t.muted, size: 20),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 5,
                        activeTrackColor: t.accent,
                        inactiveTrackColor: scheme.onSurface.withValues(alpha: 0.12),
                        thumbColor: t.accent,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8, elevation: 2),
                        overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
                        trackShape: const RoundedRectSliderTrackShape(),
                      ),
                      child: Slider(
                        value: shown.inMilliseconds.clamp(0, rLen.inMilliseconds) / 1000,
                        max: rLen.inMilliseconds <= 0 ? 1 : rLen.inMilliseconds / 1000,
                        onChangeStart: (v) => setState(() => _drag = v),
                        onChanged: (v) => setState(() => _drag = v),
                        onChangeEnd: (v) {
                          setState(() => _drag = null);
                          c.seekTo(rStart + Duration(milliseconds: (v * 1000).round()));
                        },
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Row(
                      children: [
                        Text(clock(shown), style: _timeStyle(t)),
                        const Spacer(),
                        Text('−${clock(rLen - shown)}', style: _timeStyle(t)),
                      ],
                    ),
                  ),
                  if (hasChapters) ...[
                    // The whole book, under the chapter: a bar split by chapter, then its times.
                    const SizedBox(height: 10),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: _BookBar(
                        chapterStarts: [for (var i = 0; i < tl.chapterCount; i++) tl.chapterBounds(i).$1],
                        total: tl.total,
                        position: rStart + shown,
                        current: ch,
                        fill: t.accent,
                        track: scheme.onSurface.withValues(alpha: 0.12),
                        currentTrack: t.accent.withValues(alpha: 0.28),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Row(
                        children: [
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: clock(rStart + shown),
                                  style: TextStyle(color: scheme.onSurface),
                                ),
                                TextSpan(text: ' / ${clock(tl.total)}'),
                              ],
                            ),
                            style: _timeStyle(t),
                          ),
                          const Spacer(),
                          Text(
                            '$pct% · ${words(left)} left${c.speed == 1 ? '' : ' at ${_speed(c.speed)}'}',
                            style: _timeStyle(t),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        if (hasChapters)
                          IconButton(
                            tooltip: 'Previous chapter',
                            iconSize: 32,
                            icon: const Icon(Icons.skip_previous_rounded),
                            onPressed: c.previousChapter,
                          ),
                        IconButton(
                          tooltip: 'Back ${s.skipBack.inSeconds} seconds',
                          icon: SkipIcon(seconds: s.skipBack.inSeconds, forward: false, size: 36),
                          onPressed: c.skipBack,
                        ),
                        RoundPlay(playing: c.playing, onTap: c.toggle),
                        IconButton(
                          tooltip: 'Forward ${s.skipForward.inSeconds} seconds',
                          icon: SkipIcon(seconds: s.skipForward.inSeconds, forward: true, size: 36),
                          onPressed: c.skipForward,
                        ),
                        if (hasChapters)
                          IconButton(
                            tooltip: 'Next chapter',
                            iconSize: 32,
                            icon: const Icon(Icons.skip_next_rounded),
                            onPressed: c.nextChapter,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        color: scheme.onSurface.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Row(
                        children: [
                          _Action(
                            label: 'Speed',
                            top: Text(
                              _speed(c.speed),
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                                color: c.speed != 1.0 ? t.accent : null,
                              ),
                            ),
                            onTap: () => showSpeed(context),
                          ),
                          _Action(
                            label: c.sleepRemaining != null ? clock(c.sleepRemaining!) : 'Sleep',
                            active: c.sleepRemaining != null,
                            top: Icon(
                              c.sleepRemaining != null ? Icons.bedtime_rounded : Icons.bedtime_outlined,
                              size: 22,
                              color: c.sleepRemaining != null ? t.accent : null,
                            ),
                            onTap: () => showSleep(context),
                          ),
                          _Action(
                            label: 'Bookmark',
                            top: const Icon(Icons.bookmark_border_rounded, size: 22),
                            onTap: () => showBookmarks(context),
                          ),
                          if (hasChapters)
                            _Action(
                              label: 'Chapters',
                              top: const Icon(Icons.format_list_bulleted_rounded, size: 22),
                              onTap: () => showChapters(context),
                            ),
                          _Action(
                            label: 'History',
                            top: const Icon(Icons.history_rounded, size: 22),
                            onTap: () => showHistory(context),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

TextStyle _timeStyle(SbTokens t) =>
    TextStyle(fontSize: 12.5, color: t.muted, fontFeatures: const [FontFeature.tabularFigures()]);

String _speed(double s) {
  final txt = s.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
  return '${txt}x';
}

class _Action extends StatelessWidget {
  const _Action({required this.label, required this.top, required this.onTap, this.active = false});
  final String label;
  final Widget top;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final t = SbTokens.of(context);
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(height: 24, child: Center(child: top)),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.fade,
                softWrap: false,
                style: TextStyle(
                  fontSize: 11.5,
                  color: active ? t.accent : t.muted,
                  fontWeight: FontWeight.w500,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ sheets

Future<void> showChapters(BuildContext context) {
  final c = AppScope.of(context).controller;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final tl = c.timeline;
          if (tl == null) return const SizedBox();
          final t = SbTokens.of(context);
          final cur = c.chapterIndex;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SheetTitle('Chapters', subtitle: '${tl.chapterCount} chapters · ${words(tl.total)}'),
              Expanded(
                child: ListView.builder(
                  controller: scroll,
                  itemCount: tl.chapterCount,
                  itemBuilder: (context, i) {
                    final (start, end) = tl.chapterBounds(i);
                    final isCur = i == cur;
                    final past = i < cur;
                    return Material(
                      color: isCur ? t.accent.withValues(alpha: 0.14) : Colors.transparent,
                      child: InkWell(
                        onTap: () {
                          c.jumpToChapter(i);
                          Navigator.pop(sheet);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 30,
                                child: Text('${i + 1}', style: TextStyle(fontSize: 12, color: t.muted)),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      tl.chapters[i].title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: isCur ? t.accent : (past ? t.muted : null),
                                        fontWeight: isCur ? FontWeight.w600 : FontWeight.w400,
                                      ),
                                    ),
                                    if (isCur) ...[
                                      const SizedBox(height: 6),
                                      ThinBar(
                                        value:
                                            (c.position - start).inMilliseconds /
                                            (end - start).inMilliseconds.clamp(1, 1 << 40),
                                        height: 3,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(clock(end - start), style: TextStyle(fontSize: 12, color: t.muted)),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

Future<void> showBookmarks(BuildContext context) {
  final m = AppScope.of(context);
  final c = m.controller;
  final book = c.book;
  if (book == null) return Future.value();

  Future<String?> askNote(BuildContext ctx, String initial, String title) {
    final text = TextEditingController(text: initial);
    return showDialog<String>(
      context: ctx,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: text,
          autofocus: true,
          maxLines: 3,
          minLines: 1,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Note (optional)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, text.text.trim()), child: const Text('Save')),
        ],
      ),
    );
  }

  String label(Duration pos) {
    final tl = c.timeline!;
    final i = tl.chapterAt(pos);
    if (i < 0) return clock(pos);
    return 'Ch. ${i + 1} · ${clock(pos - tl.chapters[i].start)}';
  }

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      builder: (context, scroll) => ListenableBuilder(
        listenable: m,
        builder: (context, _) {
          final t = SbTokens.of(context);
          final marks = m.bookmarks(book.id);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 12, 4),
                child: Row(
                  children: [
                    const Expanded(child: Text('Bookmarks', style: SheetTitle.style)),
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.bookmark_add_outlined),
                      label: const Text('Add here'),
                      onPressed: () async {
                        // Take the spot first, so it is the moment the button was pressed.
                        final id = m.addBookmarkHere();
                        if (id == null || !context.mounted) return;
                        final existing = m.bookmarks(book.id).where((x) => x.id == id).firstOrNull?.note ?? '';
                        if (!context.mounted) return;
                        final note = await askNote(context, existing, 'Bookmark ${label(c.position)}');
                        if (note != null) m.updateBookmarkNote(id, note);
                      },
                    ),
                  ],
                ),
              ),
              Expanded(
                child: marks.isEmpty
                    ? const EmptyNote(
                        icon: Icons.bookmark_add_outlined,
                        text: 'No bookmarks yet.\nTap "Add here" to mark this spot.',
                      )
                    : ListView.builder(
                        controller: scroll,
                        itemCount: marks.length,
                        itemBuilder: (context, i) {
                          final b = marks[i];
                          return ListTile(
                            leading: Icon(Icons.bookmark_rounded, color: t.accent),
                            title: Text(label(b.position)),
                            subtitle: b.note.isEmpty
                                ? null
                                : Text(b.note, maxLines: 3, overflow: TextOverflow.ellipsis),
                            onTap: () {
                              c.jumpTo(b.fileIndex, b.positionInFile);
                              Navigator.pop(sheet);
                            },
                            trailing: PopupMenuButton<String>(
                              tooltip: 'Bookmark options',
                              onSelected: (v) async {
                                if (v == 'note') {
                                  final note = await askNote(context, b.note, 'Edit note');
                                  if (note != null) m.updateBookmarkNote(b.id, note);
                                } else {
                                  m.deleteBookmark(b.id);
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'note', child: Text('Edit note')),
                                PopupMenuItem(value: 'delete', child: Text('Delete')),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

Future<void> showHistory(BuildContext context) {
  final m = AppScope.of(context);
  final c = m.controller;
  final book = c.book;
  if (book == null) return Future.value();
  final entries = m.store.history(book.id);
  final t = SbTokens.of(context);
  String reason(SaveReason r) => switch (r) {
    SaveReason.pause => 'paused',
    SaveReason.seek => 'moved from here',
    SaveReason.chapter => 'changed chapter',
    SaveReason.sleep => 'sleep timer',
    SaveReason.close => 'closed',
    SaveReason.jump => 'jumped from here',
    SaveReason.reset => 'started over',
  };
  String chapterLabel(Duration pos) {
    final tl = c.timeline!;
    final i = tl.chapterAt(pos);
    if (i < 0) return clock(pos);
    return 'Ch. ${i + 1} · ${clock(pos - tl.chapters[i].start)}';
  }

  String when(DateTime at) {
    final d = DateTime.now().difference(at);
    if (d.inMinutes < 1) return 'just now';
    if (d.inHours < 1) return '${d.inMinutes} min ago';
    if (d.inDays < 1) return '${d.inHours} h ago';
    if (d.inDays < 7) return '${d.inDays} d ago';
    return '${at.day}/${at.month}/${at.year}';
  }

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      builder: (context, scroll) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SheetTitle('Where was I?', subtitle: 'Your last places in this book. Tap one to go back to it.'),
          Expanded(
            child: entries.isEmpty
                ? const EmptyNote(
                    icon: Icons.history_rounded,
                    text: 'Nothing yet. Your places show up here as you listen, skip and jump.',
                  )
                : ListView.builder(
                    controller: scroll,
                    itemCount: entries.length,
                    itemBuilder: (context, i) {
                      final e = entries[i];
                      return ListTile(
                        leading: Icon(Icons.bookmark_border_rounded, color: t.muted),
                        title: Text(chapterLabel(e.position)),
                        subtitle: Text('${when(e.at)} · ${reason(e.reason)}'),
                        trailing: Text(words(e.position), style: TextStyle(color: t.muted, fontSize: 12)),
                        onTap: () {
                          c.jumpTo(e.fileIndex, e.positionInFile);
                          Navigator.pop(sheet);
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    ),
  );
}

Future<void> showSpeed(BuildContext context) {
  final m = AppScope.of(context);
  final c = m.controller;
  return showModalBottomSheet<void>(
    context: context,
    builder: (sheet) => ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final t = SbTokens.of(context);
        void setSpeed(double v) {
          final x = ((v.clamp(0.5, 3.0)) * 20).round() / 20;
          c.setSpeed(x);
          m.updateSettings((s) => s.speed = x);
        }

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SheetTitle('Playback speed'),
              Center(
                child: Text(
                  _speed(c.speed),
                  style: TextStyle(fontSize: 40, fontWeight: FontWeight.w800, color: t.accent, letterSpacing: -1),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Slower',
                      icon: const Icon(Icons.remove_rounded),
                      onPressed: () => setSpeed(c.speed - 0.05),
                    ),
                    Expanded(
                      child: Slider(
                        value: c.speed,
                        min: 0.5,
                        max: 3.0,
                        divisions: 50,
                        onChanged: (v) => c.setSpeed((v * 20).round() / 20),
                        onChangeEnd: (v) => m.updateSettings((s) => s.speed = c.speed),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Faster',
                      icon: const Icon(Icons.add_rounded),
                      onPressed: () => setSpeed(c.speed + 0.05),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                child: ChoiceGrid(
                  labels: [for (final v in _speeds) _speed(v)],
                  selected: _speeds.indexWhere((v) => (c.speed - v).abs() < 0.01),
                  onTap: (i) => setSpeed(_speeds[i]),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

const _speeds = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0];

Future<void> showSleep(BuildContext context) {
  final m = AppScope.of(context);
  final c = m.controller;
  return showModalBottomSheet<void>(
    context: context,
    builder: (sheet) => ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final t = SbTokens.of(context);
        final on = c.sleepRemaining != null;
        void start(Duration d) {
          c.startSleepTimer(d);
          if (!c.playing) c.play();
          Navigator.pop(sheet);
        }

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SheetTitle(
                'Sleep timer',
                subtitle: on
                    ? (c.sleepAtChapterEnd
                          ? 'Stopping at the end of this chapter'
                          : 'Stopping in ${clock(c.sleepRemaining!)}')
                    : m.settings.sleepFadeOut
                    ? 'Fades out, then pauses.'
                    : 'Pauses when the time is up.',
              ),
              if (on)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Row(
                    children: [
                      if (!c.sleepAtChapterEnd)
                        FilledButton.tonal(
                          onPressed: () => c.extendSleep(const Duration(minutes: 5)),
                          child: const Text('+5 min'),
                        ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () {
                          c.cancelSleep();
                          Navigator.pop(sheet);
                        },
                        child: const Text('Turn off'),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: ChoiceGrid(
                  labels: [for (final mins in _sleepMinutes) '$mins min'],
                  onTap: (i) => start(Duration(minutes: _sleepMinutes[i])),
                ),
              ),
              ListTile(
                leading: Icon(Icons.last_page_rounded, color: t.accent),
                title: const Text('End of this chapter'),
                onTap: () {
                  c.sleepAtEndOfChapter();
                  if (!c.playing) c.play();
                  Navigator.pop(sheet);
                },
              ),
              ListTile(
                leading: Icon(Icons.timer_outlined, color: t.accent),
                title: Text('Default (${m.settings.sleepDefault.inMinutes} min)'),
                onTap: () => start(m.settings.sleepDefault),
              ),
            ],
          ),
        );
      },
    ),
  );
}

const _sleepMinutes = [5, 10, 15, 20, 30, 45, 60, 90];

/// The whole book as one thin bar, split into chapters: played part filled,
/// the current chapter's track tinted.
class _BookBar extends StatelessWidget {
  const _BookBar({
    required this.chapterStarts,
    required this.total,
    required this.position,
    required this.current,
    required this.fill,
    required this.track,
    required this.currentTrack,
  });
  final List<Duration> chapterStarts;
  final Duration total;
  final Duration position;
  final int current;
  final Color fill, track, currentTrack;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(size: const Size.fromHeight(5), painter: _BookBarPainter(this)),
  );
}

class _BookBarPainter extends CustomPainter {
  _BookBarPainter(this.bar);
  final _BookBar bar;

  @override
  void paint(Canvas canvas, Size size) {
    final totalMs = bar.total.inMilliseconds;
    if (totalMs <= 0) return;
    final n = bar.chapterStarts.length;
    // Gaps between chapters only while each chapter still gets some width.
    final gap = size.width / n >= 8 ? 2.0 : 0.0;
    final played = bar.position.inMilliseconds / totalMs * size.width;
    final r = Radius.circular(size.height / 2);
    final paint = Paint();
    for (var i = 0; i < n; i++) {
      final a = bar.chapterStarts[i].inMilliseconds / totalMs * size.width;
      final b = (i + 1 < n ? bar.chapterStarts[i + 1].inMilliseconds / totalMs : 1.0) * size.width;
      final left = a + (i == 0 ? 0 : gap / 2), right = b - (i == n - 1 ? 0 : gap / 2);
      if (right <= left) continue;
      final seg = RRect.fromLTRBR(left, 0, right, size.height, r);
      paint.color = i == bar.current ? bar.currentTrack : bar.track;
      canvas.drawRRect(seg, paint);
      if (played > left) {
        canvas.save();
        canvas.clipRRect(seg);
        paint.color = bar.fill;
        canvas.drawRect(Rect.fromLTRB(left, 0, played.clamp(left, right), size.height), paint);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_BookBarPainter old) =>
      old.bar.position != bar.position ||
      old.bar.current != bar.current ||
      old.bar.total != bar.total ||
      old.bar.fill != bar.fill ||
      old.bar.track != bar.track ||
      !listEquals(old.bar.chapterStarts, bar.chapterStarts);
}
