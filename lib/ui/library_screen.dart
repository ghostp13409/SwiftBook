import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../app/app_model.dart';
import '../core/library/library_store.dart';
import '../core/library/series.dart';
import '../core/settings.dart';
import 'book_actions.dart';
import 'common.dart';
import 'storage_access.dart';
import 'theme.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.onOpenPlayer});

  /// Called after a book starts, to switch to the player.
  final VoidCallback onOpenPlayer;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  bool _searching = false;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _play(AppModel m, Book b) async {
    await m.controller.open(b.id, autoplay: true);
    widget.onOpenPlayer();
  }

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    return ListenableBuilder(
      listenable: m,
      builder: (context, _) {
        if (m.settings.roots.isEmpty) return const _EmptyLibrary();
        final books = m.visibleBooks;
        final cont = (m.filter == LibraryFilter.all && m.query.isEmpty) ? m.continueBook : null;
        final t = SbTokens.of(context);
        return RefreshIndicator(
          onRefresh: m.rescan,
          color: t.accent,
          edgeOffset: MediaQuery.paddingOf(context).top + 64,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              _appBar(context, m),
              if (_searching) SliverToBoxAdapter(child: _searchField(context, m)),
              SliverToBoxAdapter(child: _chips(context, m)),
              if (m.scanning)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ThinBar(value: m.scanTotal == 0 ? 0 : m.scanDone / m.scanTotal),
                        const SizedBox(height: 6),
                        Text(
                          m.scanTotal == 0
                              ? 'Looking for audiobooks…'
                              : 'Reading ${m.scanDone} of ${m.scanTotal} files',
                          style: TextStyle(fontSize: 12, color: t.muted),
                        ),
                      ],
                    ),
                  ),
                ),
              if (m.restoreOffer case final offer?) SliverToBoxAdapter(child: _RestoreOffer(file: offer)),
              if (cont != null)
                SliverToBoxAdapter(
                  child: _ContinueCard(book: cont, onPlay: () => _play(m, cont)),
                ),
              if (books.isEmpty && !m.scanning)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Text(
                      m.query.isNotEmpty
                          ? 'No books match "${m.query}"'
                          : m.filter == LibraryFilter.series
                          ? 'No series yet. Long-press a book and choose Edit details to add one.'
                          : 'No books here yet',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: t.muted),
                    ),
                  ),
                )
              else if (m.filter == LibraryFilter.series)
                SliverPadding(
                  padding: const EdgeInsets.only(bottom: 24),
                  sliver: SliverList.list(
                    children: [for (final g in m.visibleSeries) _SeriesSection(group: g, onTap: (b) => _play(m, b))],
                  ),
                )
              else if (m.settings.layout == LibraryLayout.grid)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  sliver: SliverLayoutBuilder(
                    builder: (context, box) {
                      // Square cover plus two measured lines of text, so rows fit at any width or font size.
                      const gap = 14.0;
                      final cols = (box.crossAxisExtent / 214).ceil().clamp(2, 8);
                      final cell = (box.crossAxisExtent - gap * (cols - 1)) / cols;
                      return SliverGrid(
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          mainAxisSpacing: 18,
                          crossAxisSpacing: gap,
                          mainAxisExtent: cell + _GridBook.textHeight(context),
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (context, i) => _GridBook(book: books[i], onTap: () => _play(m, books[i])),
                          childCount: books.length,
                        ),
                      );
                    },
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.only(bottom: 24),
                  sliver: SliverList.builder(
                    itemCount: books.length,
                    itemBuilder: (context, i) => _ListBook(book: books[i], onTap: () => _play(m, books[i])),
                  ),
                ),
              // Room for the floating mini player and tab bar.
              SliverToBoxAdapter(child: SizedBox(height: MediaQuery.paddingOf(context).bottom)),
            ],
          ),
        );
      },
    );
  }

  Widget _appBar(BuildContext context, AppModel m) {
    final bg = Theme.of(context).scaffoldBackgroundColor;
    return SliverAppBar.medium(
      title: const Text('Library'),
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      actions: [
        IconButton(
          tooltip: _searching ? 'Close search' : 'Search',
          icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
          onPressed: () => setState(() {
            _searching = !_searching;
            if (!_searching) {
              _search.clear();
              m.setQuery('');
            }
          }),
        ),
        PopupMenuButton<Object>(
          tooltip: 'Sort and view',
          icon: const Icon(Icons.sort_rounded),
          onSelected: (v) {
            if (v is LibrarySort) m.setSort(v);
            if (v is LibraryLayout) m.updateSettings((s) => s.layout = v);
          },
          itemBuilder: (_) => [
            for (final (s, label) in [
              (LibrarySort.recent, 'Recently played'),
              (LibrarySort.title, 'Title'),
              (LibrarySort.author, 'Author'),
              (LibrarySort.added, 'Recently added'),
            ])
              CheckedPopupMenuItem(value: s, checked: m.sort == s, child: Text(label)),
            const PopupMenuDivider(),
            CheckedPopupMenuItem(
              value: LibraryLayout.grid,
              checked: m.settings.layout == LibraryLayout.grid,
              child: const Text('Grid'),
            ),
            CheckedPopupMenuItem(
              value: LibraryLayout.list,
              checked: m.settings.layout == LibraryLayout.list,
              child: const Text('List'),
            ),
          ],
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _searchField(BuildContext context, AppModel m) {
    final t = SbTokens.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: TextField(
        controller: _search,
        autofocus: true,
        onChanged: m.setQuery,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Title, author or narrator',
          prefixIcon: const Icon(Icons.search_rounded),
          filled: true,
          fillColor: t.surface2,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(99), borderSide: BorderSide.none),
        ),
      ),
    );
  }

  Widget _chips(BuildContext context, AppModel m) {
    final t = SbTokens.of(context);
    final items = [
      (LibraryFilter.all, 'All'),
      (LibraryFilter.listening, 'Listening'),
      (LibraryFilter.notStarted, 'Not started'),
      (LibraryFilter.finished, 'Finished'),
      (LibraryFilter.series, 'Series'),
    ];
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        children: [
          for (final (f, label) in items)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text('$label ${m.count(f)}'),
                selected: m.filter == f,
                onSelected: (_) => m.setFilter(f),
                showCheckmark: false,
                selectedColor: t.accent,
                backgroundColor: t.surface2,
                side: BorderSide.none,
                shape: const StadiumBorder(),
                labelStyle: TextStyle(
                  color: m.filter == f ? t.onAccent : null,
                  fontWeight: m.filter == f ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ContinueCard extends StatelessWidget {
  const _ContinueCard({required this.book, required this.onPlay});
  final Book book;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    final t = SbTokens.of(context);
    final scheme = Theme.of(context).colorScheme;
    final p = m.progressOf(book.id);
    final chapterIdx = p == null ? -1 : _chapterAt(book, p.position);
    final sub = [
      if (chapterIdx >= 0) 'Ch. ${chapterIdx + 1} of ${book.chapters.length}',
      '${words(m.leftOf(book))} left',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(t.radius),
        child: InkWell(
          borderRadius: BorderRadius.circular(t.radius),
          onTap: onPlay,
          onLongPress: () => showBookActions(context, book),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                CoverImage(book: book, size: 64, showTitle: false, radius: 10),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CONTINUE LISTENING',
                        style: TextStyle(
                          fontSize: 11,
                          letterSpacing: 0.9,
                          fontWeight: FontWeight.w700,
                          color: t.accent,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        book.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: t.muted),
                      ),
                      const SizedBox(height: 10),
                      ThinBar(value: m.fractionOf(book)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(t.material ? 16 : 23)),
                  child: Icon(Icons.play_arrow_rounded, color: t.onAccent),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

int _chapterAt(Book b, Duration pos) {
  var found = -1;
  for (var i = 0; i < b.chapters.length; i++) {
    if (b.chapters[i].start <= pos) found = i;
  }
  return found;
}

class _RestoreOffer extends StatelessWidget {
  const _RestoreOffer({required this.file});
  final File file;

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    final t = SbTokens.of(context);
    final at = file.lastModifiedSync();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(t.radius),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.settings_backup_restore_rounded, color: t.accent),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Welcome back. Restore your places?',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'A backup from ${at.day}/${at.month}/${at.year} has your places, bookmarks and settings.',
                style: TextStyle(fontSize: 13, color: t.muted),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: m.dismissRestoreOffer, child: const Text('Not now')),
                  FilledButton(
                    onPressed: () {
                      final messenger = ScaffoldMessenger.of(context);
                      try {
                        final r = m.restore(file.readAsStringSync());
                        messenger.showSnackBar(
                          SnackBar(content: Text('Restored ${r.matched} book${r.matched == 1 ? '' : 's'}')),
                        );
                      } catch (e) {
                        messenger.showSnackBar(SnackBar(content: Text('Could not restore: $e')));
                      }
                      m.dismissRestoreOffer();
                    },
                    child: const Text('Restore'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SeriesSection extends StatelessWidget {
  const _SeriesSection({required this.group, required this.onTap});
  final SeriesGroup group;
  final void Function(Book) onTap;

  @override
  Widget build(BuildContext context) {
    final t = SbTokens.of(context);
    final m = AppScope.of(context);
    final left = group.books.fold(
      Duration.zero,
      (sum, b) => sum + (b.finishedAt != null ? Duration.zero : m.leftOf(b)),
    );
    final done = group.books.where((b) => b.finishedAt != null).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  group.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                '$done of ${group.books.length} done · ${words(left)} left',
                style: TextStyle(fontSize: 12, color: t.muted),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 150 + _GridBook.textHeight(context),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: group.books.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) => SizedBox(
              width: 150,
              child: _GridBook(book: group.books[i], onTap: () => onTap(group.books[i])),
            ),
          ),
        ),
        const SizedBox(height: 10),
      ],
    );
  }
}

class _GridBook extends StatelessWidget {
  const _GridBook({required this.book, required this.onTap});
  final Book book;
  final VoidCallback onTap;

  static const _title = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600);
  static const _sub = TextStyle(fontSize: 12);

  /// Height of the text under a cover, measured with the phone's font size.
  static double textHeight(BuildContext context) {
    final base = DefaultTextStyle.of(context).style;
    final scaler = MediaQuery.textScalerOf(context);
    double line(TextStyle st) {
      final tp = TextPainter(
        text: TextSpan(text: 'Ag', style: base.merge(st)),
        textScaler: scaler,
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final h = tp.height;
      tp.dispose();
      return h;
    }

    return 8 + line(_title) + 2 + line(_sub) + 2;
  }

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    final t = SbTokens.of(context);
    final f = m.fractionOf(book);
    return InkWell(
      onTap: onTap,
      onLongPress: () => showBookActions(context, book),
      borderRadius: BorderRadius.circular(t.coverRadius),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CoverImage(book: book),
                if (book.series != null)
                  Positioned(
                    left: 6,
                    top: 6,
                    child: _Badge(book.seriesIndex == null ? book.series! : '${book.series} #${book.seriesIndex}'),
                  ),
                if (book.finishedAt != null)
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: _Badge('Done', color: t.accent, text: t.onAccent),
                  )
                else if (f > 0)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: ClipRRect(
                      borderRadius: BorderRadius.vertical(bottom: Radius.circular(t.coverRadius)),
                      child: Container(
                        height: 4,
                        color: Colors.black.withValues(alpha: 0.4),
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: f.clamp(0.02, 1.0),
                          heightFactor: 1,
                          child: ColoredBox(color: t.accent),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(book.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _title),
          const SizedBox(height: 2),
          Text(
            [if (book.author != null) book.author!, words(book.duration)].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _sub.copyWith(color: t.muted),
          ),
        ],
      ),
    );
  }
}

class _ListBook extends StatelessWidget {
  const _ListBook({required this.book, required this.onTap});
  final Book book;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    final t = SbTokens.of(context);
    final f = m.fractionOf(book);
    return InkWell(
      onTap: onTap,
      onLongPress: () => showBookActions(context, book),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Row(
          children: [
            CoverImage(book: book, size: 56, showTitle: false, radius: 8),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    [
                      if (book.author != null) book.author!,
                      if (book.series != null)
                        book.seriesIndex == null ? book.series! : '${book.series} #${book.seriesIndex}',
                      words(book.duration),
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: t.muted),
                  ),
                  if (f > 0) ...[const SizedBox(height: 8), ThinBar(value: f, height: 3)],
                ],
              ),
            ),
            if (book.finishedAt != null) ...[
              const SizedBox(width: 10),
              Icon(Icons.check_circle_rounded, color: t.accent, size: 20),
            ],
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.label, {this.color, this.text});
  final String label;
  final Color? color;
  final Color? text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: color ?? Colors.black.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(
      label,
      style: TextStyle(color: text ?? Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700),
    ),
  );
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary();

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    final t = SbTokens.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.headphones_rounded, size: 64, color: t.accent),
            const SizedBox(height: 20),
            Text(
              'Welcome to SwiftBook',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Text(
              'Choose the folder where you keep your audiobooks. SwiftBook looks through every folder inside it '
              'and works out your books: single files, folders of chapters, or both.',
              textAlign: TextAlign.center,
              style: TextStyle(color: t.muted, height: 1.4),
            ),
            const SizedBox(height: 28),
            FilledButton.icon(
              icon: const Icon(Icons.folder_open_rounded),
              label: const Text('Choose folder'),
              style: FilledButton.styleFrom(
                backgroundColor: t.accent,
                foregroundColor: t.onAccent,
                minimumSize: const Size(220, 52),
              ),
              onPressed: () => addFolderFlow(context, m),
            ),
            const SizedBox(height: 14),
            Text(
              'SwiftBook needs access to your files to read them. It never changes your audiobooks or uploads anything.',
              textAlign: TextAlign.center,
              style: TextStyle(color: t.muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

/// Permission, then folder picker, then scan.
Future<void> addFolderFlow(BuildContext context, AppModel m) async {
  final messenger = ScaffoldMessenger.of(context);
  if (!await requestStorageAccess()) {
    messenger.showSnackBar(const SnackBar(content: Text('SwiftBook needs file access to read your audiobooks.')));
    return;
  }
  final path = await pickAudiobookFolder();
  if (path == null) return;
  await m.addRoot(path);
}
