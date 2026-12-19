import 'package:flutter_test/flutter_test.dart';
import 'package:swiftbook/core/library/library_store.dart';
import 'package:swiftbook/core/settings.dart';

void main() {
  test('defaults match the mockups', () {
    final s = Settings();
    expect(s.skipBack, const Duration(seconds: 30));
    expect(s.skipForward, const Duration(seconds: 30));
    expect(s.speed, 1.0);
    expect(s.rewindOnResume, const Duration(seconds: 5));
    expect(s.sleepDefault, const Duration(minutes: 30));
    expect(s.style, AppStyle.swiftbook);
    expect(s.themeMode, ThemeChoice.system);
    expect(s.wallpaperColors, isTrue);
    expect(s.autoBackup, isTrue);
  });

  test('settings round-trip through the store, unknown keys ignored', () {
    final store = LibraryStore.inMemory();
    addTearDown(store.close);
    expect(store.loadSettings().skipBack, const Duration(seconds: 30));
    final s = store.loadSettings()
      ..skipBack = const Duration(seconds: 10)
      ..skipForward = const Duration(seconds: 45)
      ..speed = 1.4
      ..style = AppStyle.materialYou
      ..accent = 0xFF4FA3F7
      ..trueBlack = true
      ..wallpaperColors = false
      ..autoBackup = false
      ..roots = ['/sdcard/Audiobooks', '/sdcard/More'];
    store.saveSettings(s);
    final back = store.loadSettings();
    expect(back.skipBack, const Duration(seconds: 10));
    expect(back.skipForward, const Duration(seconds: 45));
    expect(back.speed, 1.4);
    expect(back.style, AppStyle.materialYou);
    expect(back.accent, 0xFF4FA3F7);
    expect(back.trueBlack, isTrue);
    expect(back.wallpaperColors, isFalse);
    expect(back.autoBackup, isFalse);
    expect(back.roots, ['/sdcard/Audiobooks', '/sdcard/More']);
  });

  test('a corrupt settings value falls back to defaults instead of crashing', () {
    expect(Settings.fromJson('{not json').skipBack, const Duration(seconds: 30));
    expect(Settings.fromJson('{"skipBack": "x", "style": "nope"}').style, AppStyle.swiftbook);
  });
}
