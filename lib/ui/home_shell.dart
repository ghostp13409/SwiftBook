import 'package:material_ui/material_ui.dart';

import 'common.dart';
import 'library_screen.dart';
import 'player_screen.dart';
import 'settings_screen.dart';
import 'theme.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _tab = 0);
      },
      child: Scaffold(
        body: IndexedStack(index: _tab, children: [
          LibraryScreen(onOpenPlayer: () => setState(() => _tab = 1)),
          const PlayerScreen(),
          const SettingsScreen(),
        ]),
        bottomNavigationBar: ListenableBuilder(
          listenable: m.controller,
          builder: (context, _) => Column(mainAxisSize: MainAxisSize.min, children: [
            if (_tab != 1 && m.controller.book != null) _MiniPlayer(onTap: () => setState(() => _tab = 1)),
            NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) {
                if (i == 0 && _tab != 0) m.reload();
                setState(() => _tab = i);
              },
              destinations: const [
                NavigationDestination(icon: Icon(Icons.auto_stories_outlined), selectedIcon: Icon(Icons.auto_stories_rounded), label: 'Library'),
                NavigationDestination(icon: Icon(Icons.play_circle_outline_rounded), selectedIcon: Icon(Icons.play_circle_rounded), label: 'Now playing'),
                NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings_rounded), label: 'Settings'),
              ],
            ),
          ]),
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
    final c = AppScope.of(context).controller;
    final t = SbTokens.of(context);
    final book = c.book!;
    final tl = c.timeline!;
    final ch = c.chapterIndex;
    final frac = tl.total.inMilliseconds == 0 ? 0.0 : c.position.inMilliseconds / tl.total.inMilliseconds;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      child: Material(
        color: t.surface2,
        borderRadius: BorderRadius.circular(t.radius),
        clipBehavior: Clip.antiAlias,
        elevation: 3,
        child: InkWell(
          onTap: onTap,
          child: Stack(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 4, 10),
              child: Row(children: [
                CoverImage(book: book, size: 40, showTitle: false, radius: 8),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(book.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                    if (ch >= 0)
                      Text('${ch + 1} · ${tl.chapters[ch].title}', maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: t.muted)),
                  ]),
                ),
                IconButton(
                  tooltip: 'Back',
                  icon: SkipIcon(seconds: AppScope.of(context).settings.skipBack.inSeconds, forward: false, size: 26),
                  onPressed: c.skipBack,
                ),
                IconButton(
                  tooltip: c.playing ? 'Pause' : 'Play',
                  icon: Icon(c.playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 30),
                  onPressed: c.toggle,
                ),
              ]),
            ),
            Positioned(left: 12, right: 12, bottom: 3, child: ThinBar(value: frac, height: 2)),
          ]),
        ),
      ),
    );
  }
}
