# Tunomize

A local music player for Android and Windows, built with Flutter. Browse songs, artists, albums and genres, edit track details, and build playlists from files on your device.

[Feature tour](docs/index.html) · [Releases](https://github.com/tepou21626/tunomize/releases) · [Report an issue](https://github.com/tepou21626/tunomize/issues/new)

<img src="docs/songs.png" width="300" alt="Songs ordered by release year"> <img src="docs/genres.png" width="300" alt="Genre filters in dark mode">

The screenshots show Flutter widgets populated with sample tracks.

## Set up a development environment

Install [Flutter](https://docs.flutter.dev/get-started/install) and [Git LFS](https://git-lfs.com/). CI uses Flutter 3.50.3. Choose a target before running the app.

- **Android** — Install Android Studio, the Android SDK and JDK 17. Run `flutter doctor --android-licenses`. Start an emulator or connect a phone with USB debugging enabled.
- **Windows** — On Windows, install Visual Studio with the **Desktop development with C++** workload. Enable Developer Mode for plugin symlinks.

```sh
git lfs install
git clone https://github.com/tepou21626/tunomize.git
cd tunomize
git lfs pull
flutter doctor -v
flutter pub get
flutter devices
```

Resolve any Flutter Doctor errors for your chosen target. Run `flutter run -d windows` for desktop. For Android, replace DEVICE_ID with the identifier from `flutter devices`.

```sh
flutter run -d DEVICE_ID
```

## First playback

1. Put MP3 files in Music or Downloads on the target device. An emulator has its own storage.
2. On Android, allow music and audio access at launch. Nearby devices permission is used for optional Bluetooth autoplay.
3. Open **Library → Songs** and tap a row to play. Use the sort menu to order playback by title, release year or when you added the song.
4. If the library is empty, check the music folders in Settings. If you denied access, allow it in Android app permissions, then choose **Rescan folders**.

## Test and build

```sh
flutter analyze
flutter test
flutter build apk --release
```

The APK is in `build/app/outputs/flutter-apk/`. On Windows, run `flutter build windows --release` and keep the whole `build/windows/x64/runner/Release/` folder together. Linux test runners need SQLite (libsqlite3-dev on Ubuntu).

## Feature tour

To refresh both screenshots on Windows, run `flutter test --dart-define=CAPTURE=true test/library_test.dart`. The capture uses Segoe UI and sample metadata.

Open [docs/index.html](docs/index.html) locally to preview the site. To serve it with GitHub Pages, choose **Settings → Pages → Deploy from a branch**, then select the branch containing the site and **/docs**.
