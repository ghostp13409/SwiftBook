# SwiftBook: Sirin feature parity list

Source for Sirin: its Google Play page (version 0.4.151, updated 19 Aug 2025), read on 19 Dec 2026.
"Play" = in Sirin's store description. "Usual" = standard in audiobook players and probably in Sirin, but the store page does not say so.

Release column: **1** = first usable build (the core you asked for), **2** = parity, **later** = nice to have.

## Library

| # | Feature | Sirin | SwiftBook | Release |
|---|---|---|---|---|
| 1 | Pick one or more root folders and scan them | Play (local storage) | Yes, several roots, folders inside folders | 1 |
| 2 | Work out books on its own: one file = a book, a folder of chapter files = a book, mixed layouts | Usual | Yes, with rules you can see and fix (merge / split a folder) | 1 |
| 3 | Formats: mp3, m4a/m4b, FLAC, ogg, opus, WMA, WV and others | Play | mp3, m4a/m4b/mp4, FLAC, ogg, opus, wav, aac first; WMA/WV if Android can play them | 1 |
| 4 | Read tags: title, author, narrator, year, cover, description | Play | Yes; also cover.jpg/folder.jpg in the folder | 1 |
| 5 | Chapters from ID3 (CHAP) and MP4/M4B | Play | Yes; for folders, each file is a chapter | 1 |
| 6 | Series grouping | Play | Yes, from tags or folder names, with series number | 2 |
| 7 | Edit a book (title, author, series, cover) | Play | Yes; edits are kept in the app, files untouched | 2 |
| 8 | Delete / hide a book | Play | Yes (Sirin users report some books can't be deleted) | 2 |
| 9 | Rescan, auto rescan on start | Usual | Yes; rescans never touch progress | 1 |
| 10 | Sort and filter: recent, title, author, progress; Not started / Listening / Finished | Usual | Yes | 1 |
| 11 | Search | Usual | Yes | 2 |
| 12 | Grid or list view | Usual | Yes | 1 |
| 13 | Show the book title, not the series name, as the main title | Sirin review complaint | Yes | 1 |

## Playback

| # | Feature | Sirin | SwiftBook | Release |
|---|---|---|---|---|
| 14 | Play / pause, next / previous chapter | Usual | Yes | 1 |
| 15 | Skip back / forward, intervals set in Settings | Usual | Yes, separate back and forward values (5 s to 5 min) | 1 |
| 16 | Gestures to seek | Play | Swipe on the cover, double-tap left/right | 2 |
| 17 | Playback speed | Play | 0.5x to 3.0x, per book or global | 1 |
| 18 | Sleep timer | Play | Minutes or end of chapter; shake to extend; fade out | 1 (timer), 2 (shake, fade) |
| 19 | Chapter list with jump | Play (chapters) | Yes, with chapter progress | 1 |
| 20 | Bookmarks with notes | Usual | Yes | 2 |
| 21 | Rewind a few seconds after a pause (auto rewind) | Usual | Yes, setting | 2 |
| 22 | Pause on headphone unplug, resume on reconnect | Usual | Yes | 1 |
| 23 | Volume boost / skip silence | Usual | Yes (Android audio effects) | later |

## Progress (the reason for the app)

| # | Feature | Sirin | SwiftBook | Release |
|---|---|---|---|---|
| 24 | Remember position per book | Usual, but Sirin loses it | Saved every 5 s and on every pause, seek, chapter change, app close | 1 |
| 25 | Progress survives rescans, renames and app updates | Broken in Sirin | Book identity from files, not paths only; rescans never reset progress | 1 |
| 26 | Position history ("where was I?") | No | Last 50 positions per book, tap to go back | 1 |
| 27 | Mark finished / reset | Usual | Yes | 1 |
| 28 | Backup and restore of progress, bookmarks, settings | Usual | One JSON file, plus automatic daily backup | 2 |
| 29 | Listening stats | Usual | Time per day, books finished | later |

## Android

| # | Feature | Sirin | SwiftBook | Release |
|---|---|---|---|---|
| 30 | Media notification and lock screen controls | Play ("media controls") | Yes, with chapter-aware skip | 1 |
| 31 | Quick Settings / now-playing media panel | Usual | Yes (same media session) | 1 |
| 32 | Bluetooth / headset buttons | Usual | Yes | 1 |
| 33 | Home-screen widget with cover, progress and all controls | Not in Sirin's listing | Yes, two sizes, resizable | 2 |
| 34 | Android Auto | Play (What's new) | Yes | later |

## Look and settings

| # | Feature | Sirin | SwiftBook | Release |
|---|---|---|---|---|
| 35 | Theme | Usual (light/dark) | Light / dark / system; Material You or SwiftBook style; accent colour; true black | 1 |
| 36 | Everything customisable in Settings | Partial | Skip values, speed, sleep timer, auto rewind, library layout, scan rules | 1 |

## Left out on purpose

| # | Feature | Sirin | SwiftBook |
|---|---|---|---|
| 37 | Built-in torrent client (torrent file, magnet link, Wi-Fi only) | Play | Not planned: it's a local player, and Sirin users report it uses mobile data even with "Wi-Fi only" on. Ask Parth. |
| 38 | Paid features ($9.99 in-app) | Play | None: free and open source |

## How SwiftBook keeps progress safe

1. The position lives in a small database on the phone (SQLite, written in safe mode), not in a settings file.
2. It is saved every 5 seconds while playing, and right away on pause, seek, chapter change, sleep timer end, and when the app goes to the background.
3. A book is known by its files (name, size and length), so a rescan, a moved folder or an app update finds the same book and keeps its place.
4. The last 50 positions per book are kept, so one bad save never loses the place for good.
5. The daily backup file can be copied off the phone.
