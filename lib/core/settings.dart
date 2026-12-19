import 'dart:convert';

enum AppStyle { swiftbook, materialYou }

enum ThemeChoice { system, light, dark }

enum LibraryLayout { grid, list }

/// Everything the user can change in Settings. Stored as one JSON value;
/// a missing or bad field falls back to its default.
class Settings {
  Settings();

  // Playback
  Duration skipBack = const Duration(seconds: 30);
  Duration skipForward = const Duration(seconds: 30);
  double speed = 1.0;
  Duration rewindOnResume = const Duration(seconds: 5);
  bool pauseOnUnplug = true;

  // Sleep timer
  Duration sleepDefault = const Duration(minutes: 30);
  bool sleepFadeOut = true;
  bool sleepShakeToExtend = true;

  // Look
  AppStyle style = AppStyle.swiftbook;
  ThemeChoice themeMode = ThemeChoice.system;
  int accent = 0xFFF2994A;
  bool trueBlack = false;

  /// Material You takes its colours from the wallpaper (Android 12+).
  bool wallpaperColors = true;

  /// Writes a backup of progress and bookmarks to Internal storage/SwiftBook/Backups once a day.
  bool autoBackup = true;
  LibraryLayout layout = LibraryLayout.grid;

  // Library
  List<String> roots = [];
  bool rescanOnStart = true;

  static const skipChoices = [5, 10, 15, 20, 30, 45, 60, 90, 120, 180, 300];

  String toJson() => jsonEncode({
        'skipBack': skipBack.inSeconds,
        'skipForward': skipForward.inSeconds,
        'speed': speed,
        'rewindOnResume': rewindOnResume.inSeconds,
        'pauseOnUnplug': pauseOnUnplug,
        'sleepDefault': sleepDefault.inMinutes,
        'sleepFadeOut': sleepFadeOut,
        'sleepShakeToExtend': sleepShakeToExtend,
        'style': style.name,
        'themeMode': themeMode.name,
        'accent': accent,
        'trueBlack': trueBlack,
        'wallpaperColors': wallpaperColors,
        'autoBackup': autoBackup,
        'layout': layout.name,
        'roots': roots,
        'rescanOnStart': rescanOnStart,
      });

  static Settings fromJson(String? text) {
    final s = Settings();
    if (text == null) return s;
    Map<String, dynamic> m;
    try {
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic>) return s;
      m = decoded;
    } catch (_) {
      return s;
    }
    T? get<T>(String k) => m[k] is T ? m[k] as T : null;
    Duration? secs(String k) => get<num>(k) == null ? null : Duration(seconds: get<num>(k)!.toInt());
    E? named<E extends Enum>(List<E> values, String k) {
      final n = get<String>(k);
      for (final v in values) {
        if (v.name == n) return v;
      }
      return null;
    }

    s.skipBack = secs('skipBack') ?? s.skipBack;
    s.skipForward = secs('skipForward') ?? s.skipForward;
    s.speed = get<num>('speed')?.toDouble().clamp(0.5, 3.0) ?? s.speed;
    s.rewindOnResume = secs('rewindOnResume') ?? s.rewindOnResume;
    s.pauseOnUnplug = get<bool>('pauseOnUnplug') ?? s.pauseOnUnplug;
    final sleep = get<num>('sleepDefault');
    if (sleep != null) s.sleepDefault = Duration(minutes: sleep.toInt());
    s.sleepFadeOut = get<bool>('sleepFadeOut') ?? s.sleepFadeOut;
    s.sleepShakeToExtend = get<bool>('sleepShakeToExtend') ?? s.sleepShakeToExtend;
    s.style = named(AppStyle.values, 'style') ?? s.style;
    s.themeMode = named(ThemeChoice.values, 'themeMode') ?? s.themeMode;
    s.accent = get<int>('accent') ?? s.accent;
    s.trueBlack = get<bool>('trueBlack') ?? s.trueBlack;
    s.wallpaperColors = get<bool>('wallpaperColors') ?? s.wallpaperColors;
    s.autoBackup = get<bool>('autoBackup') ?? s.autoBackup;
    s.layout = named(LibraryLayout.values, 'layout') ?? s.layout;
    s.roots = (get<List>('roots') ?? const []).whereType<String>().toList();
    s.rescanOnStart = get<bool>('rescanOnStart') ?? s.rescanOnStart;
    return s;
  }
}
