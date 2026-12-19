import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app/app_model.dart';
import 'app/audio_handler.dart';
import 'app/covers.dart';
import 'app/frame_stats.dart';
import 'app/just_audio_engine.dart';
import 'app/shake_to_extend.dart';
import 'app/widget_sync.dart';
import 'core/library/library_store.dart';
import 'core/playback/playback_controller.dart';
import 'core/settings.dart';
import 'ui/common.dart';
import 'ui/home_shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final support = await getApplicationSupportDirectory();
  final cache = await getApplicationCacheDirectory();
  final store = LibraryStore.open('${support.path}${Platform.pathSeparator}library.db');
  final settings = store.loadSettings();
  final covers = CoverCache('${cache.path}${Platform.pathSeparator}covers');
  final engine = JustAudioEngine();

  late final AppModel model;
  final controller = PlaybackController(store: store, engine: engine, settings: () => model.settings);
  model = AppModel(store: store, controller: controller, covers: covers, settings: settings);

  await AudioService.init(
    builder: () => SwiftBookAudioHandler(controller, covers),
    config: AudioServiceConfig(
      androidNotificationChannelId: 'io.github.ghostp13409.swiftbook.playback',
      androidNotificationChannelName: 'Playback',
      androidNotificationIcon: 'drawable/ic_stat_swiftbook',
      androidStopForegroundOnPause: true,
      fastForwardInterval: settings.skipForward,
      rewindInterval: settings.skipBack,
    ),
  );

  model.reload();
  // Reopen the last book, paused, so the player and media controls are ready.
  final last = store.recentlyPlayed().firstOrNull;
  if (last != null) await controller.open(last.id);
  // Keep the library's progress in step with playback.
  controller.addListener(() {
    final b = controller.book;
    if (b != null && !controller.playing) model.reloadProgress(b.id);
  });

  WidgetSync(model).start();
  FrameStats().start();
  ShakeToExtend(model).start();

  runApp(SwiftBookApp(model: model));
  if (settings.rescanOnStart && settings.roots.isNotEmpty) model.rescan();
}

class SwiftBookApp extends StatelessWidget {
  const SwiftBookApp({super.key, required this.model});
  final AppModel model;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      model: model,
      child: ListenableBuilder(
        listenable: model,
        builder: (context, _) => DynamicColorBuilder(
          builder: (lightDynamic, darkDynamic) {
            final s = model.settings;
            final useWall = s.style == AppStyle.materialYou && s.wallpaperColors;
            return MaterialApp(
              title: 'SwiftBook',
              debugShowCheckedModeBanner: false,
              themeMode: switch (s.themeMode) {
                ThemeChoice.light => ThemeMode.light,
                ThemeChoice.dark => ThemeMode.dark,
                ThemeChoice.system => ThemeMode.system,
              },
              theme: buildTheme(s, Brightness.light, dynamicScheme: useWall ? lightDynamic?.harmonized() : null),
              darkTheme: buildTheme(s, Brightness.dark, dynamicScheme: useWall ? darkDynamic?.harmonized() : null),
              home: const HomeShell(),
            );
          },
        ),
      ),
    );
  }
}
