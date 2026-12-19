import 'package:material_ui/material_ui.dart';

import '../core/library/library_store.dart';
import 'common.dart';
import 'edit_book_screen.dart';
import 'theme.dart';

/// Long-press menu for a book.
Future<void> showBookActions(BuildContext context, Book book) {
  final m = AppScope.of(context);
  final t = SbTokens.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Row(
                children: [
                  CoverImage(book: book, size: 56, showTitle: false, radius: 8),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(book.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (book.author != null) book.author!,
                            if (book.narrator != null) 'read by ${book.narrator}',
                          ].join(' · '),
                          style: TextStyle(fontSize: 12.5, color: t.muted),
                        ),
                        Text(
                          '${words(book.duration)} · ${book.files.length} file${book.files.length == 1 ? '' : 's'} · '
                          '${book.chapters.isEmpty ? 'no chapters' : '${book.chapters.length} chapters'}',
                          style: TextStyle(fontSize: 12, color: t.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(),
            if (book.finishedAt == null)
              ListTile(
                leading: const Icon(Icons.check_circle_outline_rounded),
                title: const Text('Mark as finished'),
                onTap: () {
                  m.setFinished(book, true);
                  Navigator.pop(sheet);
                },
              )
            else
              ListTile(
                leading: const Icon(Icons.remove_done_rounded),
                title: const Text('Mark as not finished'),
                onTap: () {
                  m.setFinished(book, false);
                  Navigator.pop(sheet);
                },
              ),
            ListTile(
              leading: const Icon(Icons.restart_alt_rounded),
              title: const Text('Start again from the beginning'),
              subtitle: const Text('Your current place stays in "Where was I?"'),
              onTap: () async {
                Navigator.pop(sheet);
                if (m.controller.book?.id == book.id) await m.controller.pause();
                m.resetProgress(book);
                if (m.controller.book?.id == book.id) {
                  await m.controller.seekTo(Duration.zero, reason: SaveReason.reset);
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit details'),
              subtitle: const Text('Title, author, narrator, series, cover'),
              onTap: () {
                Navigator.pop(sheet);
                Navigator.of(context)
                    .push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => EditBookScreen(book: book)));
              },
            ),
            ListTile(
              leading: const Icon(Icons.visibility_off_outlined),
              title: const Text('Hide from library'),
              subtitle: const Text('Keeps your place. Bring it back in Settings'),
              onTap: () {
                Navigator.pop(sheet);
                m.setHidden(book, true);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('${book.title} hidden'),
                    action: SnackBarAction(label: 'Undo', onPressed: () => m.setHidden(book, false)),
                  ),
                );
              },
            ),
            if (book.description != null) ...[
              const Divider(),
              Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 4), child: _FoldingText(book.description!)),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Text(book.path, style: TextStyle(fontSize: 11, color: t.muted)),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Long text shown as a few lines, with More / Less.
class _FoldingText extends StatefulWidget {
  const _FoldingText(this.text);
  final String text;

  @override
  State<_FoldingText> createState() => _FoldingTextState();
}

class _FoldingTextState extends State<_FoldingText> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final t = SbTokens.of(context);
    final style = TextStyle(fontSize: 13.5, color: t.muted, height: 1.45);
    return LayoutBuilder(
      builder: (context, box) {
        final tp = TextPainter(
          text: TextSpan(text: widget.text, style: DefaultTextStyle.of(context).style.merge(style)),
          textScaler: MediaQuery.textScalerOf(context),
          textDirection: TextDirection.ltr,
          maxLines: 4,
        )..layout(maxWidth: box.maxWidth);
        final long = tp.didExceedMaxLines;
        tp.dispose();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              alignment: Alignment.topCenter,
              child: Text(
                widget.text,
                maxLines: _open ? null : 4,
                overflow: _open ? null : TextOverflow.ellipsis,
                style: style,
              ),
            ),
            if (long)
              TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 36)),
                onPressed: () => setState(() => _open = !_open),
                child: Text(_open ? 'Less' : 'More'),
              ),
          ],
        );
      },
    );
  }
}
