"""Builds a small test library of real, playable (silent) MP3 audiobooks.

Each MP3 frame is MPEG-2 Layer III, 8 kbps, 16 kHz, mono with empty audio
data, which every decoder plays as silence. 1 hour is about 3.6 MB.

    python tool/make_test_library.py OUT_DIR

Layouts made:
  Test Author/Folder Book/        3 chapter files + cover.png
  Single File With Chapters.mp3   ID3 CHAP chapters + embedded cover
  Series Author/Two Disc Book/CD 1, CD 2/  disc subfolders
  Eleven Hours.mp3                11 h, a chapter every hour
  Mixed Folder/                   two albums in one folder
"""
import os
import struct
import sys
import zlib

FRAME = bytes([0xFF, 0xF3, 0x18, 0xC0]) + bytes(32)  # 36 bytes, 576 samples @ 16 kHz
FRAME_SECONDS = 576 / 16000


def syncsafe(n):
    return bytes([(n >> 21) & 0x7F, (n >> 14) & 0x7F, (n >> 7) & 0x7F, n & 0x7F])


def frame(fid, body):
    return fid.encode() + syncsafe(len(body)) + b"\x00\x00" + body


def text(fid, value):
    return frame(fid, b"\x03" + value.encode("utf-8"))


def chap(eid, start_ms, end_ms, title):
    body = eid.encode() + b"\x00" + struct.pack(">IIII", start_ms, end_ms, 0xFFFFFFFF, 0xFFFFFFFF)
    return frame("CHAP", body + text("TIT2", title))


def ctoc(ids):
    body = b"toc\x00" + bytes([0x03, len(ids)]) + b"".join(i.encode() + b"\x00" for i in ids)
    return frame("CTOC", body)


def apic(png):
    return frame("APIC", b"\x00image/png\x00\x03\x00" + png)


def id3(frames):
    data = b"".join(frames)
    return b"ID3\x04\x00\x00" + syncsafe(len(data)) + data


def png(w, h, rgb):
    raw = b"".join(b"\x00" + bytes(rgb) * w for _ in range(h))

    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)

    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def mp3(path, seconds, frames):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    count = int(seconds / FRAME_SECONDS)
    with open(path, "wb") as f:
        f.write(id3(frames + [text("TLEN", str(int(seconds * 1000)))]))
        block = FRAME * 4096
        full, rest = divmod(count, 4096)
        for _ in range(full):
            f.write(block)
        f.write(FRAME * rest)


def main(out):
    # 1. A folder of chapter files with a folder cover
    d = os.path.join(out, "Test Author", "Folder Book")
    for i, name in enumerate(["The Beginning", "The Middle", "The End"], 1):
        mp3(os.path.join(d, f"{i:02d} - {name}.mp3"), 20 * 60,
            [text("TIT2", name), text("TALB", "Folder Book"), text("TPE1", "Test Author"),
             text("TRCK", f"{i}/3")])
    with open(os.path.join(d, "cover.png"), "wb") as f:
        f.write(png(300, 300, (47, 72, 88)))

    # 2. One file with chapters and an embedded cover
    secs, n = 30 * 60, 5
    ids = [f"ch{i}" for i in range(n)]
    chapters = [chap(ids[i], i * secs * 1000 // n, (i + 1) * secs * 1000 // n, f"Part {i + 1}") for i in range(n)]
    mp3(os.path.join(out, "Single File With Chapters.mp3"), secs,
        [text("TALB", "Single File With Chapters"), text("TPE1", "Chapter Writer"),
         frame("TXXX", b"\x03NARRATOR\x00Sam Reader"), ctoc(ids), *chapters, apic(png(300, 300, (138, 59, 44)))])

    # 3. Disc subfolders
    for disc in (1, 2):
        for t in (1, 2):
            mp3(os.path.join(out, "Series Author", "Two Disc Book", f"CD {disc}", f"{t:02d}.mp3"), 10 * 60,
                [text("TALB", "Two Disc Book"), text("TPE1", "Series Author"), text("TPOS", str(disc)),
                 text("TRCK", str(t)), frame("TXXX", b"\x03SERIES\x00Test Series"),
                 frame("TXXX", b"\x03SERIES-PART\x001")])

    # 4. A long book: 11 hours, a chapter every hour
    hours = 11
    ids = [f"h{i}" for i in range(hours)]
    chapters = [chap(ids[i], i * 3600_000, (i + 1) * 3600_000, f"Hour {i + 1}") for i in range(hours)]
    mp3(os.path.join(out, "Eleven Hours.mp3"), hours * 3600,
        [text("TALB", "Eleven Hours"), text("TPE1", "Long Writer"), ctoc(ids), *chapters,
         apic(png(300, 300, (76, 61, 120)))])

    # 5. Two different albums in one folder
    for album in ("Alpha", "Beta"):
        for t in (1, 2):
            mp3(os.path.join(out, "Mixed Folder", f"{album} {t}.mp3"), 5 * 60,
                [text("TALB", album), text("TPE1", "Mixed Writer"), text("TRCK", str(t)),
                 text("TIT2", f"{album} part {t}")])


if __name__ == "__main__":
    main(sys.argv[1])
