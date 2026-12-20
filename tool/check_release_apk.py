"""Checks a built APK still holds the resources looked up by name at runtime.

The release build's resource shrinker drops anything not referenced from
code. audio_service finds the notification icon and media button icons by
name, so if they go missing the media notification never appears and Android
freezes the app in the background, stopping playback.

Usage: python tool/check_release_apk.py [path/to/app-release.apk]
"""

import glob
import os
import subprocess
import sys

REQUIRED = [
    "drawable/ic_stat_swiftbook",
    "drawable/audio_service_play_arrow",
    "drawable/audio_service_pause",
    "drawable/audio_service_fast_forward",
    "drawable/audio_service_fast_rewind",
    "drawable/audio_service_skip_next",
    "drawable/audio_service_skip_previous",
    "drawable/audio_service_stop",
]


def find_aapt2() -> str:
    sdk = os.environ.get("ANDROID_HOME") or os.environ.get("ANDROID_SDK_ROOT")
    if not sdk:
        sdk = os.path.join(os.environ.get("LOCALAPPDATA", ""), "Android", "Sdk")
    found = sorted(glob.glob(os.path.join(sdk, "build-tools", "*", "aapt2*")))
    if not found:
        sys.exit("aapt2 not found; set ANDROID_HOME")
    return found[-1]


def main() -> None:
    apk = sys.argv[1] if len(sys.argv) > 1 else "build/app/outputs/flutter-apk/app-release.apk"
    out = subprocess.run(
        [find_aapt2(), "dump", "resources", apk], capture_output=True, text=True, encoding="utf-8", errors="replace", check=True
    ).stdout
    names = {line.split()[2] for line in out.splitlines() if line.strip().startswith("resource 0x")}
    missing = [r for r in REQUIRED if r not in names]
    if missing:
        print(f"FAIL {apk}: missing {', '.join(missing)}")
        sys.exit(1)
    print(f"OK {apk}: all {len(REQUIRED)} runtime resources present")


if __name__ == "__main__":
    main()
