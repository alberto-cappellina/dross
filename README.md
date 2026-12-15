<p align="center"><img src="docs/logo.png" alt="Dross" width="360"></p>

# Dross

Desktop app (macOS, Linux, Windows) to see what an Android phone keeps about you, and to remove it.
It talks to the phone through `adb`, so it reads the storage of other apps (e.g. `Android/data`)
without root, and nothing leaves your computer.

Five sections:

- **File**: images, documents, video, audio and risky files (keys, keystores, heap dumps, APKs),
  grouped by app with the space they take, plus the leftovers of deleted files (trash, thumbnails,
  caches). Preview, EXIF data, PDF and text viewers, download to the computer, and **shred**
  (overwrite with random bytes, then delete).
- **Recover**: what the phone still holds of deleted files. Android's trash keeps the original file,
  thumbnail caches keep a small copy. Pick files and copy them to the computer, or put trash files
  back in their folder on the phone.
- **Audit**: for every installed app, the sensitive permissions, tracker SDKs, and whether it was
  installed outside a store; plus active accessibility services and device administrators.
- **Duplicates**: the same photo copied across apps and folders (perceptual hash).
- **Secrets**: API keys, tokens, private keys and passwords left in text files, searched on the
  phone and shown masked.

<p align="center">
  <img src="docs/screenshots/files.jpg" alt="Files grouped by app" width="48%">
  <img src="docs/screenshots/recover.jpg" alt="Recoverable files" width="48%">
  <img src="docs/screenshots/audit.jpg" alt="App audit" width="48%">
  <img src="docs/screenshots/duplicates.jpg" alt="Duplicate photos" width="48%">
  <img src="docs/screenshots/secrets.jpg" alt="Secrets found in text files" width="48%">
  <img src="docs/screenshots/exif.jpg" alt="EXIF data of a photo" width="48%">
</p>

The screenshots show a fictional phone (made-up apps, drawn pictures); see [Demo mode](#demo-mode).

> **How safe is the shredding? Safe up to a point, with no guarantee.**
> Dross overwrites a file with random bytes and then deletes it. On a phone's flash memory this
> does **not** prove that the old data is gone: the system may have kept other copies of the same
> blocks, and the storage controller decides where data really lives. If the phone is encrypted
> (the default on modern Android) recovery is very unlikely, but "very unlikely" is not "impossible".
> When you need certainty, use a factory reset. More in [Limits](#limits-read-before-relying-on-it).
> Shredding is also irreversible: there is no undo, so download what you want to keep first.

## Run

Needs Flutter 3.x and `adb` ([platform-tools](https://developer.android.com/tools/releases/platform-tools))
with USB debugging enabled on the phone.

```
flutter run -d macos      # or: linux, windows
flutter test
dart run tool/list.dart   # headless: prints the groups found on the connected phone (needs a phone)
```

`adb` is found on `PATH`, in the usual SDK folders, or via the `ADB` environment variable.
On macOS the App Sandbox is turned off (see `macos/Runner/*.entitlements`), otherwise the app
cannot launch `adb`.

## Usage

Click an image to select it, use the magnifier on it to preview. The checklist menu selects a whole group
or everything. **Shred** asks for confirmation and names the phone it will modify. With more than
one phone connected the app refuses to scan.

## Demo mode

`tool/demo.dart` runs the app against a fictional phone: invented apps, pictures drawn by
`tool/make_demo.py`, nothing read from a device. It is how the screenshots above were made.

```
python3 tool/make_demo.py            # once: draws the pictures (needs Pillow)
flutter build macos -t tool/demo.dart
open --env DEMO_DIR=$PWD/tool/demo build/macos/Build/Products/Release/Dross.app
```

Add `--env DEMO_SCENE=scanning` or `offline` for the loading and no-phone screens. Build again without `-t`
to get the real app back.

## Updates

At start the app asks GitHub for the latest release of this repository (one request, nothing else
is sent) and, if it is newer than the running version, offers to open the download page. To turn it
on, set `updateRepo` in `lib/src/update.dart` to `owner/repo`; the version is `version:` in
`pubspec.yaml`, mirrored in `appVersion` (a test keeps them equal). Releases need a tag such as `v0.0.2`.

## Limits (read before relying on it)

- **Overwriting is not a guarantee on flash storage: you can never be certain the data is gone.** F2FS writes copies and the controller
  remaps blocks, so old blocks may survive until TRIM. With file-based encryption recovery is
  very unlikely; for certainty use a factory reset.
- Private app data (`/data/data`) is unreachable without root.
- Images are found by extension, plus JPEG/PNG magic bytes inside the MIUI Gallery cache only.
- App sizes come from `dumpsys diskstats`, a periodic system snapshot that can lag.
- Only the shared storage (`/storage/emulated/0`) is scanned or modified.
- Shredding is irreversible. Single random pass, no undo.
- Tracker detection matches a list of known SDK package names; it is not a full analysis.
- Leftovers are recognised by location, not proven to be copies of a file that no longer exists.
- The Secrets search covers text-like files under 2 MB; PDFs, DOCX and databases are not searched.

## License

MIT, see [LICENSE](LICENSE).
