# Tunomize

A local music player for Android and Windows, built with Flutter. Browse songs, artists, albums and genres, edit track details, and build playlists from files on your device.

[Feature tour](docs/index.html) · [Releases](https://github.com/tepou21626/tunomize/releases) · [Report an issue](https://github.com/tepou21626/tunomize/issues/new)

<img src="docs/songs.png" width="300" alt="Songs ordered by release year"> <img src="docs/genres.png" width="300" alt="Genre filters in dark mode">

The screenshots show Flutter widgets populated with sample tracks.

## Review and organize music

Open **Library tools → Library health** to review missing details, inconsistent artist names, track numbering gaps and possible swaps between title, artist and album. Filename suggestions assume `Artist - Title`, optionally preceded by a track number. Check the proposed values before saving. Undo and redo apply to the current metadata draft. Use **Scan** to check the actual MP3 name tags, file availability, artwork and LRC files.

The wrench opens **Library maintenance**. After a rescan, it can link a missing library record to a unique filename and duration match. Verify the two paths before combining their history. **Organize copies** exports to a new folder using a naming pattern. Choose a destination outside your scanned folders to avoid duplicates.

The scanner includes MP3, FLAC, OGG, WAV and M4A. Playback depends on the platform decoder. Embedded tag editing, ReplayGain and device transfer are MP3 features.

## Listening and discovery

- **Discover** on Home builds local mixes from likes, album order, play counts and listening dates. Select a song before opening Discover to use it as the basis for song radio. Forgotten favorites and Time machine require dated plays recorded by this version.
- Open **Listening statistics → Recaps and activity** for monthly and yearly activity, streaks and a PNG export. The lifetime charts include albums.
- Tap **Play queue** to save or restore a named queue, import UTF-8 M3U/M3U8, export M3U8, set a sleep timer or mark an A–B loop during playback. Imports match library paths first and unique filenames second. Exports contain local file paths.
- **ReplayGain** uses negative MP3 track gain values to lower playback volume. On Windows, tap a frequency in the equalizer to change its center and Q. On Android, identifiable Bluetooth outputs can have separate EQ settings when volume protection is active.

## Transfer music between devices

Connect both devices to the same local network or hotspot. On both devices go to **Library tools → Device transfer**.

1. Choose **Send music** on either device. Select songs individually, search by album or artist, or add songs from a playlist. With an empty search, **Select results** selects the whole library.
2. Choose the sender's local network address and tap **Share**. On Windows, allow incoming connections on your private network if prompted.
3. Choose **Receive music** on the other device. Scan the QR code on Android, or enter the displayed address including the port and the certificate fingerprint. Approve the request on the sender only if the codes match.
4. Review the missing songs and start the transfer. Files go into **Music/Tunomize**. For two-way sync, select all MP3s, enable library data and opt in to **Two-way sync** on both devices. Each device must be able to accept incoming connections.

Nearby senders advertise a port over local UDP while waiting for approval. The last connected IP address can be recognized, but an address can be reassigned. Always check the fingerprint and pairing code. QR and manual entry also work on networks that block discovery.

Tunomize streams MP3s directly over HTTPS. It compares SHA-256 hashes, skips identical files and keeps both copies when different files share a name. If a connection drops, reconnect and repeat the selection. Completed files stay on disk. When a partial file is available and the sender supports resuming, transfer continues from the saved offset. The completed file is verified before publication.

After approval, choose **Continue in background** or leave the transfer screen. Reopen **Device transfer** for progress, pause or cancellation. Android runs an ongoing transfer service so you can switch apps or lock the screen. Keep both devices connected and the Windows computer awake. Closing the app, removing it from Android's recent apps, or an operating system timeout can interrupt a transfer. Reconnect to skip completed songs.

### Merge library data

Enable **Share library data** on the sender and **Merge library data** on the receiver. If the music already exists on both devices, you can merge without copying any MP3s.

- Songs match by identical file contents, even across different folders. Editing embedded tags changes the file hash.
- Likes are combined. Matching playlists keep their order and append missing songs. Existing covers, artist images and timestamped LRC files are kept. On Android, received lyrics are stored privately in Tunomize.
- Sharing selected songs includes their playlist memberships and play counts. Sharing the whole library also includes smart playlist rules and daily listening totals. When rules conflict, the receiver keeps its rule.
- New plays have unique IDs and listening dates. Merging combines distinct plays and keeps the larger legacy play count. Daily listening time still uses the higher total.
- Queue handoff is optional. When accepted, the receiver replaces its queue and loads the matched current song paused. Volume stays local.
- Full shares can optionally include content IDs for MP3s deleted through Tunomize. Review matches under **Deleted on sender**. Each local deletion requires separate confirmation and takes effect immediately, even if you subsequently cancel the transfer.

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

## Personalize playback

Open **Player and home** (the sliders icon in the top bar) to choose a view or reorder Home.

- **Immersive player** shows the cover, seek bar and transport controls. The visualizer remembers Bars, Wave, Dots or Off. It follows approximate MP3 frame gain at the playback position and skips unsupported files and files over 96 MiB.
- **Synced lyrics** replace the cover in the immersive player. Put a UTF-8 file such as `Song.lrc` beside `Song.mp3` with lines like `[00:12.50]First line`. Tap a line to seek. If the file is inaccessible, choose it manually for the current view. The limit is 1 MiB.
- **Search online** lets you edit the title and artist before sending a search to LRCLIB. Choose a synced version to preview it. If LRCLIB limits requests, the dialog shows when you can retry.
- **Edit LRC** lets you change lyrics and timestamps. Use **Create lyrics** to start from scratch. Preview changes, then choose **Save LRC** before leaving the view. Tunomize saves a UTF-8 file beside the track and asks before replacing existing lyrics. If Android blocks writes, Tunomize keeps a private copy linked to the track path. **Save as** exports a copy to a folder you choose.
- **Equalizer** offers five presets and five adjustable bands from −10 to +10 dB. Use the switch to bypass the saved curve. Android maps gains to the device's available bands and range. Windows applies MPV filters to playback and Studio previews. These controls leave music files unchanged.
- **Compact player** on Windows shrinks the window. Use the pin to keep it above other windows and the expand icon to restore its previous size and position.
- **Customize home** lets you drag sections into position, hide sections or reset the layout. Keep at least one section enabled. Sections without content appear in their saved positions when content becomes available.
- **Listening statistics** shows the last seven days or six calendar months of listening time and play starts. Lifetime rankings use the play counts of songs currently in your library. Dated history starts with this update and stays on your device.

Choose **Playlists → Overview → Create smart playlist** to combine an artist name, genre, year range, play count range and liked status. For example, set **Max plays** to `0` to find unheard songs. Songs must match every filled field. Use **Edit rules** to change a smart playlist. The current queue keeps its order as matches change.

In the theme settings, enable **Match artwork** to use the playing song's cover colors. Your selected palette applies when the cover is unavailable.

In Library, tap the heart to like or unlike a song. Open **Track options** to add it to the queue or a playlist.

On Android, open your launcher's widget picker and choose **Tunomize compact controls** (3 × 1) or **Tunomize playback** (4 × 2). Tap the widget to open Tunomize if playback is inactive.

## Library tools

Open **Library tools** from the navigation drawer.

- **Duplicate finder** compares same-size files using SHA-256 and lists possible matches by title and artist separately. Compare the paths, file sizes, durations and approximate bitrates. Previewing pauses the main player and preserves the queue. Deleting an individual file requires confirmation and removes it from playlists.
- **Batch editor** filters songs by title, album, artist or genre. Select songs across searches, fill in the tags you want to replace and review each change. Blank fields stay unchanged. The editor stages each MP3 in its folder and verifies the new tags before replacing the file. It needs write access and space for two temporary copies of the current song. If a file fails, review the error and retry that song.
- **Backup and restore** saves a JSON file with manual and smart playlists, playlist covers, likes, library play counts, listening history, the Home layout, theme, crossfade and playlist limits. The file contains readable paths and is limited to 64 MiB. Keep a separate copy of your music and other artwork.

To move to another device, copy the music, scan it in Tunomize and choose the backup. Restore matches exact paths first, then unique filenames with matching durations in whole seconds. Review unmatched songs before continuing. Existing playlists remain intact, conflicting playlists get new names and identical playlists are skipped. Likes are combined. Track counts and daily totals keep the higher value. Restoring preferences is optional. Music folders, Bluetooth autoplay and the active queue stay local.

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
