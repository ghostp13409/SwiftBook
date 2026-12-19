import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../app/app_model.dart';
import '../core/library/library_store.dart';
import 'theme.dart';

/// Makes the [AppModel] reachable from any widget.
class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.model, required super.child});

  final AppModel model;

  static AppModel of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.model;

  @override
  bool updateShouldNotify(AppScope oldWidget) => model != oldWidget.model;
}

/// 1:02:03 or 12:03.
String clock(Duration d) {
  final neg = d.isNegative;
  d = d.abs();
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  final body = h > 0 ? '$h:${_two(m)}:${_two(s)}' : '$m:${_two(s)}';
  return neg ? '-$body' : body;
}

/// 6 h 42 m, 12 m, 40 s.
String words(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60;
  if (h > 0) return m > 0 ? '$h h ${_two(m)} m' : '$h h';
  if (m > 0) return '$m m';
  return '${d.inSeconds} s';
}

String _two(int n) => n.toString().padLeft(2, '0');

/// A book's cover, or a coloured placeholder with its title.
class CoverImage extends StatefulWidget {
  const CoverImage({super.key, required this.book, this.radius, this.showTitle = true, this.size});

  final Book book;
  final double? radius;
  final bool showTitle;
  final double? size;

  @override
  State<CoverImage> createState() => _CoverImageState();
}

class _CoverImageState extends State<CoverImage> {
  String? _path;
  bool _done = false;
  String? _forFingerprint;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void didUpdateWidget(CoverImage old) {
    super.didUpdateWidget(old);
    if (old.book.fingerprint != widget.book.fingerprint) _load();
  }

  void _load() {
    final covers = AppScope.of(context).covers;
    final b = widget.book;
    if (_forFingerprint == b.fingerprint && _done) return;
    _forFingerprint = b.fingerprint;
    if (covers.knows(b)) {
      _path = covers.peek(b);
      _done = true;
      return;
    }
    _done = false;
    covers.coverFile(b).then((p) {
      if (!mounted || _forFingerprint != b.fingerprint) return;
      setState(() {
        _path = p;
        _done = true;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = SbTokens.of(context);
    final r = BorderRadius.circular(widget.radius ?? t.coverRadius);
    Widget child;
    if (_path != null) {
      child = Image.file(
        File(_path!),
        fit: BoxFit.cover,
        cacheWidth: widget.size == null ? 600 : (widget.size! * MediaQuery.devicePixelRatioOf(context)).round(),
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _placeholder(),
      );
    } else {
      child = _placeholder();
    }
    return ClipRRect(borderRadius: r, child: SizedBox(width: widget.size, height: widget.size, child: child));
  }

  Widget _placeholder() {
    final hues = [205.0, 10.0, 130.0, 260.0, 40.0, 190.0, 330.0];
    final h = hues[widget.book.fingerprint.hashCode.abs() % hues.length];
    final a = HSLColor.fromAHSL(1, h, 0.35, 0.36).toColor();
    final b = HSLColor.fromAHSL(1, h, 0.45, 0.12).toColor();
    return DecoratedBox(
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a, b])),
      child: widget.showTitle
          ? Align(
              alignment: Alignment.bottomLeft,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Text(
                  widget.book.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14, height: 1.1),
                ),
              ),
            )
          : const SizedBox.expand(),
    );
  }
}

/// Thin progress bar in the accent colour.
class ThinBar extends StatelessWidget {
  const ThinBar({super.key, required this.value, this.height = 4});
  final double value;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = SbTokens.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: LinearProgressIndicator(
        value: value.clamp(0, 1),
        minHeight: height,
        backgroundColor: t.line,
        valueColor: AlwaysStoppedAnimation(t.accent),
      ),
    );
  }
}

/// Skip button with the number of seconds drawn inside the arrow.
class SkipIcon extends StatelessWidget {
  const SkipIcon({super.key, required this.seconds, required this.forward, this.size = 30, this.color});
  final int seconds;
  final bool forward;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? IconTheme.of(context).color;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(forward ? Icons.rotate_right_rounded : Icons.rotate_left_rounded, size: size, color: c),
          Padding(
            padding: EdgeInsets.only(top: size * 0.08),
            child: Text('$seconds',
                style: TextStyle(fontSize: size * 0.3, fontWeight: FontWeight.w700, color: c, height: 1)),
          ),
        ],
      ),
    );
  }
}
