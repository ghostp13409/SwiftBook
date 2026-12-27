# Releasing SwiftBook

Releases are published on [GitHub Releases](https://github.com/ghostp13409/SwiftBook/releases) from version tags such as `v1.0.0`, `v1.0.1`, and so on.

## 1. Bump the version

Edit `version:` in `pubspec.yaml`, for example `1.0.1+2`.

- The part before `+` is the version name shown to users.
- The number after `+` is the Android version code. It must go up for every release.

## 2. Signing

Release builds are signed with a private upload key. The key and its passwords are **never committed**. They live outside the repository (or in a password manager / encrypted backup) and are wired in through `android/key.properties`, which is git-ignored:

```properties
storePassword=...
keyPassword=...
keyAlias=swiftbook-upload
storeFile=../../../SwiftBook-signing/swiftbook-upload.jks
```

`android/app/build.gradle.kts` loads this file when it exists and signs the release build with it. If the file is missing, a release build falls back to debug signing, which is only suitable for local testing and **cannot** be used to update an installed release.

The release certificate (SHA-256) is:

```text
68:50:2C:E9:19:50:D5:41:28:E0:33:17:43:CA:8D:08:DA:31:BB:E5:AE:72:1B:E3:A6:44:5B:F8:DD:D7:68:9A
```

Keep at least two backups of the keystore **and** its passwords, in separate safe places (for example a password manager and an encrypted archive). Losing the upload key means you cannot sign updates with it. If the app is on Google Play with Play App Signing enabled, you can request an upload key reset in Play Console; otherwise the key cannot be recovered.

## 3. Local release build

```sh
flutter pub get
flutter test
flutter build apk --release
flutter build appbundle --release
```

Outputs:

- `build/app/outputs/flutter-apk/app-release.apk`
- `build/app/outputs/bundle/release/app-release.aab`

## 4. Automated release (GitHub Actions)

`.github/workflows/release.yml` runs on any `v*` tag: it tests the code, builds the signed APK and AAB, checks the APK certificate, and creates the GitHub Release.

The workflow needs these repository secrets (Settings → Secrets and variables → Actions):

| Secret | Value |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | Base64 of the `.jks` keystore file |
| `ANDROID_KEYSTORE_PASSWORD` | `storePassword` |
| `ANDROID_KEY_PASSWORD` | `keyPassword` |
| `ANDROID_KEY_ALIAS` | `swiftbook-upload` |

To cut a release:

```sh
git tag v1.0.1
git push origin v1.0.1
```

If `docs/release-notes/<tag>.md` exists, it is used as the release description; otherwise GitHub generates notes from the commits.
