import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../app/app_model.dart';
import '../app/covers.dart';
import '../core/library/library_store.dart';
import 'theme.dart';

export '../core/format.dart';

/// Makes the [AppModel] reachable from any widget.
class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.model, required super.child});

  final AppModel model;

  static AppModel of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.model;

  @override
  bool updateShouldNotify(AppScope oldWidget) => model != oldWidget.model;
}

/// A book's cover, or a coloured placeholder with its title.
class CoverImage extends StatefulWidget {
  const CoverImage({
    super.key,
    required this.book,
    this.radius,
    this.showTitle = true,
    this.size,
    this.decodeWidth,
    this.filterQuality = FilterQuality.medium,
  });

  final Book book;
  final double? radius;
  final bool showTitle;
  final double? size;

  /// Pixel width to decode at, for covers drawn blurred or very small.
  final int? decodeWidth;

  /// How the image is scaled; high makes a tiny decode look like a soft blur.
  final FilterQuality filterQuality;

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
    if (CoverCache.keyOf(old.book) != CoverCache.keyOf(widget.book)) _load();
  }

  void _load() {
    final covers = AppScope.of(context).covers;
    final b = widget.book;
    if (_forFingerprint == CoverCache.keyOf(b) && _done) return;
    _forFingerprint = CoverCache.keyOf(b);
    if (covers.knows(b)) {
      _path = covers.peek(b);
      _done = true;
      return;
    }
    _done = false;
    covers.coverFile(b).then((p) {
      if (!mounted || _forFingerprint != CoverCache.keyOf(b)) return;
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
        cacheWidth:
            widget.decodeWidth ??
            (widget.size == null ? 600 : (widget.size! * MediaQuery.devicePixelRatioOf(context)).round()),
        gaplessPlayback: true,
        filterQuality: widget.filterQuality,
        errorBuilder: (_, _, _) => _placeholder(),
      );
    } else {
      child = _placeholder();
    }
    return ClipRRect(
      borderRadius: r,
      child: SizedBox(width: widget.size, height: widget.size, child: child),
    );
  }

  Widget _placeholder() {
    final hues = [205.0, 10.0, 130.0, 260.0, 40.0, 190.0, 330.0];
    final h = hues[widget.book.fingerprint.hashCode.abs() % hues.length];
    final a = HSLColor.fromAHSL(1, h, 0.35, 0.36).toColor();
    final b = HSLColor.fromAHSL(1, h, 0.45, 0.12).toColor();
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a, b]),
      ),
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
            child: Text(
              '$seconds',
              style: TextStyle(fontSize: size * 0.3, fontWeight: FontWeight.w700, color: c, height: 1),
            ),
          ),
        ],
      ),
    );
  }
}

/// The round (or, in Material You, rounded-square) play / pause button.
class RoundPlay extends StatelessWidget {
  const RoundPlay({super.key, required this.playing, required this.onTap, this.size = 76});
  final bool playing;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = SbTokens.of(context);
    final ShapeBorder shape = t.material && size > 56
        ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(size * 0.32))
        : const CircleBorder();
    return Semantics(
      button: true,
      label: playing ? 'Pause' : 'Play',
      excludeSemantics: true,
      child: Material(
        color: t.accent,
        shape: shape,
        elevation: size > 56 ? 6 : 0,
        shadowColor: t.accent.withValues(alpha: 0.5),
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                key: ValueKey(playing),
                color: t.onAccent,
                size: size * 0.56,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The title row at the top of a bottom sheet.
class SheetTitle extends StatelessWidget {
  const SheetTitle(this.title, {super.key, this.subtitle, this.trailing});
  final String title;
  final String? subtitle;
  final Widget? trailing;

  static const style = TextStyle(fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -0.2);

  @override
  Widget build(BuildContext context) {
    final t = SbTokens.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: style),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(subtitle!, style: TextStyle(fontSize: 13, color: t.muted)),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// A quiet message with an icon, for empty lists.
class EmptyNote extends StatelessWidget {
  const EmptyNote({super.key, required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = SbTokens.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: t.accent.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: Icon(icon, color: t.accent, size: 30),
            ),
            const SizedBox(height: 14),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: t.muted, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

/// Equal-width choices in rows of four.
class ChoiceGrid extends StatelessWidget {
  const ChoiceGrid({super.key, required this.labels, required this.onTap, this.selected = -1});
  final List<String> labels;
  final ValueChanged<int> onTap;
  final int selected;

  @override
  Widget build(BuildContext context) {
    final t = SbTokens.of(context);
    final scheme = Theme.of(context).colorScheme;
    const perRow = 4;
    final rows = <Widget>[];
    for (var r = 0; r < labels.length; r += perRow) {
      rows.add(
        Row(
          children: [
            for (var i = r; i < r + perRow; i++) ...[
              if (i > r) const SizedBox(width: 8),
              Expanded(
                child: i >= labels.length
                    ? const SizedBox()
                    : Material(
                        color: i == selected ? t.accent : scheme.onSurface.withValues(alpha: 0.07),
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => onTap(i),
                          child: SizedBox(
                            height: 48,
                            child: Center(
                              child: Text(
                                labels[i],
                                style: TextStyle(fontWeight: FontWeight.w600, color: i == selected ? t.onAccent : null),
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
            ],
          ],
        ),
      );
    }
    return Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[if (i > 0) const SizedBox(height: 8), rows[i]],
      ],
    );
  }
}
