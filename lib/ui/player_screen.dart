import 'package:material_ui/material_ui.dart';

import '../core/library/library_store.dart';
import 'book_actions.dart';
import 'common.dart';
import 'theme.dart';

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key});

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  double? _drag; // chapter-relative seconds while the slider is held

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    final c = m.controller;
    final t = SbTokens.of(context);
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final book = c.book;
        final tl = c.timeline;
        if (book == null || tl == null) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                'Pick a book in your library to start listening.',
                textAlign: TextAlign.center,
                style: TextStyle(color: t.muted),
              ),
            ),
          );
        }
        final pos = c.position;
        final ch = c.chapterIndex;
        final (cStart, cEnd) = ch >= 0 ? tl.chapterBounds(ch) : (Duration.zero, tl.total);
        final cLen = cEnd - cStart;
        final inChapter = pos - cStart;
        final shown = _drag != null ? Duration(milliseconds: (_drag! * 1000).round()) : inChapter;
        final left = (tl.total - pos) * (1 / c.speed);
        final s = m.settings;

        return SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final coverSize = (box.maxWidth - 48).clamp(0.0, box.maxHeight * 0.42);
              return Padding(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const SizedBox(width: 48),
                        Expanded(
                          child: Center(
                            child: Text('Now playing', style: TextStyle(fontSize: 12, color: t.muted)),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Book options',
                          icon: const Icon(Icons.more_vert_rounded),
                          onPressed: () => showBookActions(context, book),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    GestureDetector(
                      // Swipe the cover left or right to skip back or forward.
                      onHorizontalDragEnd: (d) {
                        final v = d.primaryVelocity ?? 0;
                        if (v > 300) c.skipBack();
                        if (v < -300) c.skipForward();
                      },
                      child: Center(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(t.coverRadius + 6),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.3),
                                blurRadius: 30,
                                offset: const Offset(0, 14),
                              ),
                            ],
                          ),
                          child: CoverImage(book: book, size: coverSize, radius: t.coverRadius + 6),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        book.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        [
                          if (book.author != null) book.author!,
                          if (book.narrator != null) 'read by ${book.narrator}',
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: t.muted, fontSize: 14),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (ch >= 0)
                      Material(
                        color: theme.colorScheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => showChapters(context),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${ch + 1} · ${tl.chapters[ch].title}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                                  ),
                                ),
                                Text('${ch + 1} / ${tl.chapterCount}', style: TextStyle(color: t.muted, fontSize: 12)),
                                Icon(Icons.chevron_right_rounded, color: t.muted, size: 18),
                              ],
                            ),
                          ),
                        ),
                      ),
                    const Spacer(),
                    Slider(
                      value: shown.inMilliseconds.clamp(0, cLen.inMilliseconds) / 1000,
                      max: cLen.inMilliseconds <= 0 ? 1 : cLen.inMilliseconds / 1000,
                      onChangeStart: (v) => setState(() => _drag = v),
                      onChanged: (v) => setState(() => _drag = v),
                      onChangeEnd: (v) {
                        setState(() => _drag = null);
                        c.seekTo(cStart + Duration(milliseconds: (v * 1000).round()));
                      },
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(clock(shown), style: TextStyle(fontSize: 12, color: t.muted)),
                          Text(clock(shown - cLen), style: TextStyle(fontSize: 12, color: t.muted)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Book: ${words(pos)} of ${words(tl.total)} · ${words(left)} left'
                      '${c.speed != 1.0 ? ' at ${_speed(c.speed)}' : ''}',
                      style: TextStyle(fontSize: 11.5, color: t.muted),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          tooltip: 'Previous chapter',
                          iconSize: 30,
                          icon: const Icon(Icons.skip_previous_rounded),
                          onPressed: c.previousChapter,
                        ),
                        IconButton(
                          tooltip: 'Back ${s.skipBack.inSeconds} seconds',
                          icon: SkipIcon(seconds: s.skipBack.inSeconds, forward: false, size: 34),
                          onPressed: c.skipBack,
                        ),
                        _PlayButton(playing: c.playing, onTap: c.toggle),
                        IconButton(
                          tooltip: 'Forward ${s.skipForward.inSeconds} seconds',
                          icon: SkipIcon(seconds: s.skipForward.inSeconds, forward: true, size: 34),
                          onPressed: c.skipForward,
                        ),
                        IconButton(
                          tooltip: 'Next chapter',
                          iconSize: 30,
                          icon: const Icon(Icons.skip_next_rounded),
                          onPressed: c.nextChapter,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _Action(
                          label: 'Speed',
                          top: Text(_speed(c.speed), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                          onTap: () => showSpeed(context),
                        ),
                        _Action(
                          label: c.sleepRemaining != null ? clock(c.sleepRemaining!) : 'Sleep',
                          top: Icon(
                            c.sleepRemaining != null ? Icons.bedtime_rounded : Icons.bedtime_outlined,
                            color: c.sleepRemaining != null ? t.accent : null,
                          ),
                          onTap: () => showSleep(context),
                        ),
                        _Action(
                          label: 'Bookmarks',
                          top: const Icon(Icons.bookmark_border_rounded),
                          onTap: () => showBookmarks(context),
                        ),
                        _Action(
                          label: 'Chapters',
                          top: const Icon(Icons.format_list_bulleted_rounded),
                          onTap: () => showChapters(context),
                        ),
                        _Action(
                          label: 'History',
                          top: const Icon(Icons.history_rounded),
                          onTap: () => showHistory(context),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

String _speed(double s) {
  final txt = s.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
  return '${txt}x';
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.playing, required this.onTap});
  final bool playing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = SbTokens.of(context);
    return Semantics(
      button: true,
      label: playing ? 'Pause' : 'Play',
      child: Material(
        color: t.accent,
        shape: t.material ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)) : const CircleBorder(),
        child: InkWell(
          customBorder: t.material
              ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(26))
              : const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 74,
            height: 74,
            child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 38, color: t.onAccent),
          ),
        ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.label, required this.top, required this.onTap});
  final String label;
  final Widget top;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = SbTokens.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: 24, child: Center(child: top)),
            const SizedBox(height: 4),
            Text(label, style: TextStyle(fontSize: 11, color: t.muted)),
          ],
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
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  'Chapters · ${tl.chapterCount}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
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
                    const Expanded(
                      child: Text('Bookmarks', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    ),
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
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'No bookmarks yet. Tap "Add here" to mark this spot.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: t.muted),
                          ),
                        ),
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
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text('Where was I?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              'Your last places in this book. Tap one to go back to it.',
              style: TextStyle(fontSize: 12.5, color: t.muted),
            ),
          ),
          Expanded(
            child: entries.isEmpty
                ? Center(
                    child: Text('Nothing yet', style: TextStyle(color: t.muted)),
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
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_speed(c.speed), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w700)),
                Slider(
                  value: c.speed,
                  min: 0.5,
                  max: 3.0,
                  divisions: 50,
                  onChanged: (v) => c.setSpeed((v * 20).round() / 20),
                  onChangeEnd: (v) => m.updateSettings((s) => s.speed = c.speed),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final v in [0.8, 1.0, 1.2, 1.5, 1.75, 2.0, 2.5])
                      ChoiceChip(
                        label: Text(_speed(v)),
                        selected: (c.speed - v).abs() < 0.01,
                        showCheckmark: false,
                        selectedColor: t.accent,
                        labelStyle: TextStyle(color: (c.speed - v).abs() < 0.01 ? t.onAccent : null),
                        onSelected: (_) {
                          c.setSpeed(v);
                          m.updateSettings((s) => s.speed = v);
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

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
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  on
                      ? (c.sleepAtChapterEnd
                            ? 'Stopping at the end of this chapter'
                            : 'Stopping in ${clock(c.sleepRemaining!)}')
                      : 'Sleep timer',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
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
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  const SizedBox(width: 12),
                  for (final mins in [5, 10, 15, 30, 45, 60, 90])
                    ActionChip(
                      label: Text('$mins min'),
                      onPressed: () => start(Duration(minutes: mins)),
                    ),
                ],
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
