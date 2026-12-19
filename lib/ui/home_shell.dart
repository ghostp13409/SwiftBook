import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import 'common.dart';
import 'library_screen.dart';
import 'player_screen.dart';
import 'settings_screen.dart';
import 'theme.dart';

/// Library and Settings tabs under a floating dock (mini player plus tab
/// pill), with the full player as a panel that slides up over everything
/// and is dragged back down to close.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  int _tab = 0;
  bool _open = false;
  late final AnimationController _panel = AnimationController(vsync: this, duration: const Duration(milliseconds: 380))
    ..addListener(() {
      final open = _panel.value > 0;
      if (open != _open) setState(() => _open = open);
    });

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _panel.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final m = AppScope.of(context);
    if (state == AppLifecycleState.paused || state == AppLifecycleState.detached || state == AppLifecycleState.hidden) {
      m.controller.saveNow();
      if (state == AppLifecycleState.paused) m.autoBackup();
    }
    if (state == AppLifecycleState.resumed) m.reload();
  }

  void _expand() {
    if (AppScope.of(context).controller.book == null) return;
    _panel.animateTo(1, curve: Curves.easeOutCubic);
  }

  void _collapse() => _panel.animateBack(0, curve: Curves.easeOutCubic);

  double get _height => MediaQuery.sizeOf(context).height;

  void _drag(DragUpdateDetails d) => _panel.value -= (d.primaryDelta ?? 0) / _height;

  void _settle(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (v > 600) return _collapse();
    if (v < -600) return _expand();
    _panel.value > 0.6 ? _expand() : _collapse();
  }

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_open && _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_open) {
          _collapse();
        } else {
          setState(() => _tab = 0);
        }
      },
      child: Stack(
        children: [
          // Hidden (not drawn) while the full player covers it.
          ValueListenableBuilder<double>(
            valueListenable: _panel,
            builder: (context, v, child) => Offstage(offstage: v == 1, child: child),
            child: Scaffold(
              extendBody: true,
              body: IndexedStack(
                index: _tab,
                children: [
                  LibraryScreen(onOpenPlayer: _expand),
                  const SettingsScreen(),
                ],
              ),
              bottomNavigationBar: ListenableBuilder(
                listenable: m.controller,
                builder: (context, _) => _Dock(
                  tab: _tab,
                  onTab: (i) {
                    if (i == 0 && _tab != 0) m.reload();
                    setState(() => _tab = i);
                  },
                  mini: m.controller.book == null
                      ? null
                      : GestureDetector(
                          onVerticalDragUpdate: _drag,
                          onVerticalDragEnd: _settle,
                          child: _MiniPlayer(onTap: _expand),
                        ),
                ),
              ),
            ),
          ),
          // The full player: slides up from the bottom, follows the finger down.
          AnimatedBuilder(
            animation: _panel,
            builder: (context, child) {
              final v = _panel.value;
              return Offstage(
                offstage: v == 0,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: IgnorePointer(
                        child: ColoredBox(color: Colors.black.withValues(alpha: 0.4 * v)),
                      ),
                    ),
                    Transform.translate(
                      offset: Offset(0, (1 - v) * _height),
                      child: ClipRRect(
                        // Rounded while it moves, square once it fills the screen.
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(28 * ((1 - v) / 0.15).clamp(0.0, 1.0)),
                        ),
                        child: child,
                      ),
                    ),
                  ],
                ),
              );
            },
            child: GestureDetector(
              onVerticalDragUpdate: _drag,
              onVerticalDragEnd: _settle,
              child: Scaffold(
                backgroundColor: scheme.surface,
                // Kept built while hidden, so opening it has nothing to build.
                body: PlayerScreen(onCollapse: _collapse),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Frosted glass panel used by the dock.
class Frosted extends StatelessWidget {
  const Frosted({super.key, required this.child, required this.radius});
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final r = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.45 : 0.12),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: r,
        // Grouped: the dock's panels share one blur pass per frame.
        child: BackdropFilter.grouped(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh.withValues(alpha: dark ? 0.74 : 0.82),
              borderRadius: r,
              border: Border.all(color: (dark ? Colors.white : Colors.black).withValues(alpha: dark ? 0.08 : 0.06)),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _Dock extends StatelessWidget {
  const _Dock({required this.tab, required this.onTab, required this.mini});
  final int tab;
  final ValueChanged<int> onTab;
  final Widget? mini;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    return BackdropGroup(
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, 0, 12, bottom + 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (mini != null) ...[mini!, const SizedBox(height: 10)],
            Frosted(
              radius: 30,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _NavItem(
                      icon: Icons.auto_stories_outlined,
                      selectedIcon: Icons.auto_stories_rounded,
                      label: 'Library',
                      selected: tab == 0,
                      onTap: () => onTab(0),
                    ),
                    const SizedBox(width: 4),
                    _NavItem(
                      icon: Icons.tune_rounded,
                      selectedIcon: Icons.tune_rounded,
                      label: 'Settings',
                      selected: tab == 1,
                      onTap: () => onTab(1),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = SbTokens.of(context);
    final fg = selected ? t.accent : t.muted;
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          height: 48,
          padding: EdgeInsets.symmetric(horizontal: selected ? 20 : 18),
          decoration: BoxDecoration(
            color: selected ? t.accent.withValues(alpha: 0.16) : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(selected ? selectedIcon : icon, color: fg, size: 22),
              AnimatedSize(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                child: selected
                    ? Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          label,
                          style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniPlayer extends StatelessWidget {
  const _MiniPlayer({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    final c = m.controller;
    final t = SbTokens.of(context);
    final book = c.book!;
    final tl = c.timeline!;
    final ch = c.chapterIndex;
    final hasChapters = book.chapters.length >= 2;
    final frac = tl.total.inMilliseconds == 0 ? 0.0 : c.position.inMilliseconds / tl.total.inMilliseconds;
    final sub = hasChapters && ch >= 0
        ? tl.chapters[ch].title
        : [if (book.author != null) book.author!, '${words((tl.total - c.position) * (1 / c.speed))} left'].join(' · ');
    return Frosted(
      radius: 22,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 6, 8),
                child: Row(
                  children: [
                    CoverImage(book: book, size: 46, showTitle: false, radius: 12),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            book.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            sub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: t.muted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Back ${m.settings.skipBack.inSeconds} seconds',
                      icon: SkipIcon(seconds: m.settings.skipBack.inSeconds, forward: false, size: 26),
                      onPressed: c.skipBack,
                    ),
                    RoundPlay(playing: c.playing, onTap: c.toggle, size: 44),
                  ],
                ),
              ),
              Positioned(left: 18, right: 18, bottom: 0, child: ThinBar(value: frac, height: 2.5)),
            ],
          ),
        ),
      ),
    );
  }
}
