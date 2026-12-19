import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../core/library/library_store.dart';
import 'common.dart';
import 'theme.dart';

/// Change a book's title, author, narrator, series and cover. Empty fields
/// go back to what the tags say; rescans never overwrite what you set here.
class EditBookScreen extends StatefulWidget {
  const EditBookScreen({super.key, required this.book});
  final Book book;

  @override
  State<EditBookScreen> createState() => _EditBookScreenState();
}

class _EditBookScreenState extends State<EditBookScreen> {
  late final _title = TextEditingController(text: widget.book.edits.title ?? '');
  late final _author = TextEditingController(text: widget.book.edits.author ?? '');
  late final _narrator = TextEditingController(text: widget.book.edits.narrator ?? '');
  late final _series = TextEditingController(text: widget.book.edits.series ?? '');
  late final _index = TextEditingController(text: widget.book.edits.seriesIndex ?? '');
  late String? _cover = widget.book.edits.coverPath;

  @override
  void dispose() {
    for (final c in [_title, _author, _narrator, _series, _index]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickCover() async {
    final picked = await FilePicker.pickFiles(type: FileType.image, dialogTitle: 'Choose a cover');
    if (picked.isEmpty) return;
    final bytes = await picked.first.xFile.readAsBytes();
    final dir = Directory('${(await getApplicationSupportDirectory()).path}/user_covers')..createSync(recursive: true);
    final file = File('${dir.path}/${widget.book.fingerprint}-${DateTime.now().millisecondsSinceEpoch}.img');
    await file.writeAsBytes(bytes, flush: true);
    setState(() => _cover = file.path);
  }

  void _save() {
    final m = AppScope.of(context);
    m.editBook(
      widget.book,
      BookEdits(
        title: _title.text,
        author: _author.text,
        narrator: _narrator.text,
        series: _series.text,
        seriesIndex: _index.text,
        coverPath: _cover,
      ),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.book;
    final t = SbTokens.of(context);
    final preview = Book()
      ..id = b.id
      ..fingerprint = b.fingerprint
      ..title = _title.text.isEmpty ? b.scannedTitle : _title.text
      ..coverPath = _cover ?? b.scannedCoverPath
      ..embeddedCoverFile = b.embeddedCoverFile
      ..edits = BookEdits(coverPath: _cover)
      ..files = b.files;

    Widget field(TextEditingController c, String label, String? fromTags, {TextInputType? keyboard}) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: c,
        keyboardType: keyboard,
        textCapitalization: TextCapitalization.words,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: label,
          hintText: fromTags ?? 'Not set',
          helperText: fromTags == null ? null : 'From the tags: $fromTags',
          helperMaxLines: 2,
          border: const OutlineInputBorder(),
          suffixIcon: c.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Use the tags',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => setState(c.clear),
                ),
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit details'),
        actions: [
          TextButton(onPressed: _save, child: const Text('Save')),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              CoverImage(book: preview, size: 110, radius: t.coverRadius),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: _pickCover,
                      icon: const Icon(Icons.image_outlined),
                      label: const Text('Choose cover'),
                    ),
                    if (_cover != null)
                      TextButton(
                        onPressed: () => setState(() => _cover = null),
                        child: const Text('Use the book\'s cover'),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          field(_title, 'Title', b.scannedTitle),
          field(_author, 'Author', b.scannedAuthor),
          field(_narrator, 'Narrator', b.scannedNarrator),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: field(_series, 'Series', b.scannedSeries)),
              const SizedBox(width: 12),
              Expanded(
                flex: 1,
                child: field(
                  _index,
                  '#',
                  b.scannedSeriesIndex,
                  keyboard: const TextInputType.numberWithOptions(decimal: true),
                ),
              ),
            ],
          ),
          Text(
            'Leave a field empty to use what the file\'s tags say. Scanning again never changes what you set here.',
            style: TextStyle(fontSize: 12.5, color: t.muted, height: 1.4),
          ),
        ],
      ),
    );
  }
}
