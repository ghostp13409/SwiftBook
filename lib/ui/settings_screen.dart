import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:material_ui/material_ui.dart';

import '../app/app_model.dart';

import '../core/settings.dart';
import 'common.dart';
import 'library_screen.dart';
import 'theme.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  /// Sections, as (chip label, heading); the chips jump to the headings.
  static const _sections = [
    ('Look', 'Look'),
    ('Playback', 'Playback'),
    ('Sleep', 'Sleep timer'),
    ('Library', 'Library'),
    ('Backup', 'Backup'),
    ('About', 'About'),
  ];
  static final _keys = {for (final (_, h) in _sections) h: GlobalKey()};

  static void _jump(BuildContext context, String heading) {
    final target = _keys[heading]?.currentContext;
    if (target == null) return;
    final ro = target.findRenderObject();
    if (ro == null) return;
    final position = Scrollable.of(target).position;
    final reveal = RenderAbstractViewport.of(ro).getOffsetToReveal(ro, 0).offset;
    final to = (reveal - PageHeader.pinnedExtent(context, withBottom: true) + 4).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    position.animateTo(to, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    return ListenableBuilder(
      listenable: m,
      builder: (context, _) {
        final s = m.settings;
        final t = SbTokens.of(context);
        void set(void Function(Settings s) f) => m.updateSettings(f);

        final lastBackup = m.backups.list().firstOrNull?.lastModifiedSync();
        return CustomScrollView(
          slivers: [
            PageHeader(
              title: 'Settings',
              subtitle: lastBackup == null ? 'Not backed up yet' : 'Backed up ${relativeDay(lastBackup)}',
              bottom: SizedBox(
                height: PageHeader.bottomHeight,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
                  children: [
                    for (final (label, heading) in _sections)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ActionChip(
                          label: Text(label),
                          onPressed: () => _jump(context, heading),
                          backgroundColor: t.surface2,
                          side: BorderSide.none,
                          shape: const StadiumBorder(),
                          labelStyle: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              // One Column, not a lazy list: the section chips need every heading built.
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Heading('Look', key: _keys['Look']),
                  _Group(
                    children: [
                      _Row(
                        title: 'Style',
                        trailing: SegmentedButton<AppStyle>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: AppStyle.swiftbook, label: Text('SwiftBook')),
                            ButtonSegment(value: AppStyle.materialYou, label: Text('Material You')),
                          ],
                          selected: {s.style},
                          onSelectionChanged: (v) => set((x) => x.style = v.first),
                        ),
                      ),
                      _Row(
                        title: 'Theme',
                        trailing: SegmentedButton<ThemeChoice>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: ThemeChoice.light, label: Text('Light')),
                            ButtonSegment(value: ThemeChoice.dark, label: Text('Dark')),
                            ButtonSegment(value: ThemeChoice.system, label: Text('System')),
                          ],
                          selected: {s.themeMode},
                          onSelectionChanged: (v) => set((x) => x.themeMode = v.first),
                        ),
                      ),
                      if (s.style == AppStyle.materialYou)
                        _Switch(
                          title: 'Use wallpaper colours',
                          subtitle: 'Android 12 and newer',
                          value: s.wallpaperColors,
                          onChanged: (v) => set((x) => x.wallpaperColors = v),
                        ),
                      if (s.style == AppStyle.swiftbook || !s.wallpaperColors)
                        _Row(
                          title: 'Accent colour',
                          trailing: Wrap(
                            spacing: 8,
                            children: [
                              for (final c in accentChoices)
                                GestureDetector(
                                  onTap: () => set((x) => x.accent = c),
                                  child: Container(
                                    width: 26,
                                    height: 26,
                                    decoration: BoxDecoration(
                                      color: Color(c),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: s.accent == c
                                            ? Theme.of(context).colorScheme.onSurface
                                            : Colors.transparent,
                                        width: 2,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      _Switch(
                        title: 'True black in dark mode',
                        value: s.trueBlack,
                        onChanged: (v) => set((x) => x.trueBlack = v),
                      ),
                    ],
                  ),
                  _Heading('Playback', key: _keys['Playback']),
                  _Group(
                    children: [
                      _Pick(
                        title: 'Skip back',
                        value: s.skipBack.inSeconds,
                        choices: Settings.skipChoices,
                        label: _secs,
                        onPick: (v) => set((x) => x.skipBack = Duration(seconds: v)),
                      ),
                      _Pick(
                        title: 'Skip forward',
                        value: s.skipForward.inSeconds,
                        choices: Settings.skipChoices,
                        label: _secs,
                        onPick: (v) => set((x) => x.skipForward = Duration(seconds: v)),
                      ),
                      _Pick(
                        title: 'Rewind after a pause',
                        subtitle: 'Go back a little when you resume after 10 seconds or more',
                        value: s.rewindOnResume.inSeconds,
                        choices: const [0, 2, 5, 10, 15, 30],
                        label: (v) => v == 0 ? 'Off' : _secs(v),
                        onPick: (v) => set((x) => x.rewindOnResume = Duration(seconds: v)),
                      ),
                      _Pick(
                        title: 'Default speed',
                        value: (s.speed * 100).round(),
                        choices: const [80, 90, 100, 110, 120, 125, 130, 140, 150, 175, 200, 250, 300],
                        label: (v) => '${(v / 100).toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '')}x',
                        onPick: (v) {
                          set((x) => x.speed = v / 100);
                          m.controller.setSpeed(v / 100);
                        },
                      ),
                    ],
                  ),
                  _Heading('Sleep timer', key: _keys['Sleep timer']),
                  _Group(
                    children: [
                      _Pick(
                        title: 'Default length',
                        value: s.sleepDefault.inMinutes,
                        choices: const [5, 10, 15, 20, 30, 45, 60, 90, 120],
                        label: (v) => '$v min',
                        onPick: (v) => set((x) => x.sleepDefault = Duration(minutes: v)),
                      ),
                      _Switch(
                        title: 'Fade out at the end',
                        subtitle: 'Lowers the volume over the last 10 seconds',
                        value: s.sleepFadeOut,
                        onChanged: (v) => set((x) => x.sleepFadeOut = v),
                      ),
                      _Switch(
                        title: 'Shake to add 5 minutes',
                        subtitle: 'While the timer runs',
                        value: s.sleepShakeToExtend,
                        onChanged: (v) => set((x) => x.sleepShakeToExtend = v),
                      ),
                    ],
                  ),
                  _Heading('Library', key: _keys['Library']),
                  _Group(
                    children: [
                      for (final root in s.roots)
                        ListTile(
                          leading: Icon(Icons.folder_rounded, color: t.accent),
                          title: Text(root.split('/').last, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(root, maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: IconButton(
                            tooltip: 'Remove folder',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => _confirmRemove(context, root),
                          ),
                        ),
                      ListTile(
                        leading: const Icon(Icons.create_new_folder_outlined),
                        title: const Text('Add a folder'),
                        onTap: () => addFolderFlow(context, m),
                      ),
                      ListTile(
                        leading: m.scanning
                            ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
                            : const Icon(Icons.refresh_rounded),
                        title: Text(m.scanning ? 'Scanning…' : 'Scan again now'),
                        subtitle: const Text('Your places in books are never reset by a scan'),
                        onTap: m.scanning ? null : m.rescan,
                      ),
                      _Switch(
                        title: 'Scan when the app starts',
                        value: s.rescanOnStart,
                        onChanged: (v) => set((x) => x.rescanOnStart = v),
                      ),
                      if (m.hiddenBooks.isNotEmpty)
                        ListTile(
                          leading: const Icon(Icons.visibility_off_outlined),
                          title: const Text('Hidden books'),
                          trailing: _Value('${m.hiddenBooks.length}'),
                          onTap: () => _showHidden(context),
                        ),
                    ],
                  ),
                  _Heading('Backup', key: _keys['Backup']),
                  _Group(
                    children: [
                      _Switch(
                        title: 'Back up every day',
                        subtitle:
                            'Your places, history, bookmarks and settings, to Internal storage › SwiftBook › Backups. '
                            'It stays there if the app is removed.',
                        value: s.autoBackup,
                        onChanged: (v) => set((x) => x.autoBackup = v),
                      ),
                      ListTile(
                        leading: const Icon(Icons.save_outlined),
                        title: const Text('Back up now'),
                        subtitle: Text(_lastBackup(m)),
                        onTap: () => _backupNow(context),
                      ),
                      ListTile(
                        leading: const Icon(Icons.settings_backup_restore_rounded),
                        title: const Text('Restore from a backup'),
                        subtitle: const Text('Adds to what is here; newer places on this phone are kept'),
                        onTap: () => _showRestore(context),
                      ),
                    ],
                  ),
                  _Heading('About', key: _keys['About']),
                  _Group(
                    children: [
                      ListTile(
                        title: const Text('SwiftBook'),
                        subtitle: const Text('Free and open source (GPL-3.0)\ngithub.com/ghostp13409/SwiftBook'),
                        isThreeLine: true,
                        leading: Image.asset('assets/icon.png', width: 40, height: 40),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Room for the floating tab bar.
            SliverToBoxAdapter(child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 16)),
          ],
        );
      },
    );
  }

  static String _lastBackup(AppModel m) {
    final newest = m.backups.list().firstOrNull;
    if (newest == null) return 'No backups yet';
    final at = newest.lastModifiedSync();
    String two(int n) => n.toString().padLeft(2, '0');
    return 'Last: ${at.day}/${at.month}/${at.year} ${two(at.hour)}:${two(at.minute)}';
  }

  Future<void> _backupNow(BuildContext context) async {
    final m = AppScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final f = m.backupNow();
      messenger.showSnackBar(SnackBar(content: Text('Saved ${f.uri.pathSegments.last}')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not save the backup: $e')));
    }
    m.reload();
  }

  Future<void> _restore(BuildContext context, Future<String> Function() read) async {
    final m = AppScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final r = m.restore(await read());
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            r.pending == 0
                ? 'Restored ${r.matched} book${r.matched == 1 ? '' : 's'}'
                : 'Restored ${r.matched}. ${r.pending} more will be restored when a scan finds them',
          ),
        ),
      );
    } on FormatException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not read the backup: $e')));
    }
  }

  void _showRestore(BuildContext context) {
    final m = AppScope.of(context);
    final files = m.backups.list();
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SheetTitle('Restore from a backup', subtitle: 'Newer places on this phone are kept.'),
            for (final f in files.take(7))
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(f.uri.pathSegments.last),
                onTap: () {
                  Navigator.pop(sheet);
                  _restore(context, f.readAsString);
                },
              ),
            ListTile(
              leading: const Icon(Icons.folder_open_rounded),
              title: const Text('Choose a file…'),
              onTap: () async {
                Navigator.pop(sheet);
                final picked = await FilePicker.pickFiles(dialogTitle: 'Choose a SwiftBook backup');
                if (picked.isEmpty || !context.mounted) return;
                await _restore(context, picked.first.xFile.readAsString);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showHidden(BuildContext context) {
    final m = AppScope.of(context);
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => ListenableBuilder(
        listenable: m,
        builder: (context, _) {
          final hidden = m.hiddenBooks;
          return SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                const SheetTitle('Hidden books'),
                if (hidden.isEmpty)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 8, 20, 24),
                    child: Text('All books are showing again.'),
                  ),
                for (final b in hidden)
                  ListTile(
                    leading: CoverImage(book: b, size: 40, showTitle: false, radius: 6),
                    title: Text(b.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: b.author == null ? null : Text(b.author!),
                    trailing: TextButton(onPressed: () => m.setHidden(b, false), child: const Text('Show')),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  static String _secs(int v) => v >= 60 && v % 60 == 0 ? '${v ~/ 60} min' : '$v s';

  Future<void> _confirmRemove(BuildContext context, String root) async {
    final m = AppScope.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Remove this folder?'),
        content: Text(
          'Its books leave your library. Your files are not touched, and your places in these books '
          'come back if you add the folder again.\n\n$root',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok == true) m.removeRoot(root);
  }
}

/// A setting's current value, in the accent colour, with a chevron.
class _Value extends StatelessWidget {
  const _Value(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = SbTokens.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          style: TextStyle(color: t.accent, fontSize: 14.5, fontWeight: FontWeight.w600),
        ),
        const SizedBox(width: 2),
        Icon(Icons.chevron_right_rounded, color: t.muted, size: 20),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = SbTokens.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(fontSize: 12, letterSpacing: 0.8, fontWeight: FontWeight.w700, color: t.accent),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = SbTokens.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(t.radius),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) Divider(height: 1, indent: 16, endIndent: 16, color: t.line),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.title, required this.trailing});
  final String title;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    child: SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 8,
        spacing: 12,
        children: [
          Text(title, style: const TextStyle(fontSize: 15)),
          trailing,
        ],
      ),
    ),
  );
}

class _Switch extends StatelessWidget {
  const _Switch({required this.title, this.subtitle, required this.value, required this.onChanged});
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle!),
    value: value,
    onChanged: onChanged,
  );
}

class _Pick extends StatelessWidget {
  const _Pick({
    required this.title,
    this.subtitle,
    required this.value,
    required this.choices,
    required this.label,
    required this.onPick,
  });
  final String title;
  final String? subtitle;
  final int value;
  final List<int> choices;
  final String Function(int) label;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    final t = SbTokens.of(context);
    return ListTile(
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: _Value(label(value)),
      onTap: () async {
        final picked = await showModalBottomSheet<int>(
          context: context,
          builder: (sheet) => SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SheetTitle(title),
                  for (final c in choices)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                      title: Text(label(c)),
                      trailing: c == value ? Icon(Icons.check_rounded, color: t.accent) : null,
                      onTap: () => Navigator.pop(sheet, c),
                    ),
                ],
              ),
            ),
          ),
        );
        if (picked != null) onPick(picked);
      },
    );
  }
}
