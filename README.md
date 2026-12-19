# SwiftBook

A free, open-source audiobook player for your own local files. Android first.

Point it at a folder and SwiftBook finds your books on its own: single files, folders of chapter files, folders inside folders. It reads titles, authors, covers and chapters from the files, and it never loses your place, even in a 20-hour book.

> Status: early development. Nothing to install yet.

## Planned features

- Scans one or more root folders recursively and works out what is a book
- Reads tags and chapters: ID3 (mp3) and MP4/M4B, plus cover images in the folder
- Progress saved every few seconds and on every pause, seek and chapter change, with a "Where was I?" history of recent positions
- Skip back and forward with your own intervals, speed control, sleep timer
- Media notification, lock screen, Quick Settings and headset controls
- Home-screen widget with cover, progress and all controls
- Material You or SwiftBook style, light/dark, accent colours

See [docs/parity-list.md](docs/parity-list.md) for the full feature list and [docs/mockups.html](docs/mockups.html) for the design mockups.

## Built with

Flutter.

## Licence

GPL-3.0. See [LICENSE](LICENSE). Free forever, no ads, no tracking, no paid features.
