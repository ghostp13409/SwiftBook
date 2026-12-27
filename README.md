# SwiftBook

A free, open-source audiobook player for your own local files. Android first.

Point it at a folder and SwiftBook finds your books on its own: single files, folders of chapter files, folders inside folders. It reads titles, authors, covers and chapters from the files, and it never loses your place, even in a 20-hour book.

> Status: early development. Download the latest APK from [GitHub Releases](https://github.com/ghostp13409/SwiftBook/releases), or build it from source (below).

## Features

**Library**
- Scans one or more folders, folders inside folders, and works out what is a book: one file, a folder of chapter files, CD 1 / CD 2 folders, mixed folders
- Reads tags and chapters from mp3 (ID3), m4b/m4a (MP4 chapters and Nero chapters), FLAC, Ogg and Opus; embedded covers or cover images in the folder
- Search, filters (listening, not started, finished), sorting, grid or list
- Series view in reading order
- Edit a book's title, author, narrator, series and cover; rescans never undo your edits
- Hide books you don't want to see

**Playback**
- Skip back and forward with your own intervals, chapter by chapter, or by swiping the cover
- Speed from 0.5x to 3x, rewind a little after a pause
- Sleep timer with fade-out, end of chapter, and shake to add 5 minutes
- Bookmarks with notes
- Notification, lock screen, Quick Settings and headset controls
- Home-screen widgets: large (cover, chapter, progress, every control) and small

**Your place is never lost**
- Saved every 5 seconds while playing, and at once on every pause, skip, chapter change and close
- "Where was I?" keeps your last 50 places in each book
- Places follow the file, so renaming, moving or adding files does not reset them
- Daily backup to `Internal storage/SwiftBook/Backups`, which stays if the app is removed; a fresh install offers to restore it

**Look**
- SwiftBook style or Material You (wallpaper colours), light, dark or true black, accent colours

See [docs/parity-list.md](docs/parity-list.md) for the full feature list and [docs/mockups.html](docs/mockups.html) for the design mockups.

## Build it

Needs Flutter (stable) and the Android SDK.

```sh
flutter test
flutter build apk --release
```

Signed release builds read the private signing key from `android/key.properties` (not tracked by git). See [RELEASING.md](RELEASING.md) for how signing and releases work.

SwiftBook asks for "All files access" so it can read your audiobook folders directly. It never changes your audiobooks and never uploads anything.

`tool/make_test_library.py OUT_DIR` makes a small library of silent test audiobooks in several layouts.

To check smoothness on a phone, build with `flutter build apk --release --dart-define=FRAME_STATS=true` and watch `adb logcat -s flutter`: every two seconds with movement it prints a `FRAMESTATS` line with the time between frames (8.3 ms at 120 Hz) and how many frames went over that budget. Judge smoothness on release builds only; debug builds are always slower.

## Licence

GPL-3.0. See [LICENSE](LICENSE). Free forever, no ads, no tracking, no paid features.
