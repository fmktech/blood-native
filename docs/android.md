# Android

The game runs on an x86-64 Android 14 emulator that translates arm64 code. It has not been tried on a phone.

## What to install

Blood 0.0.25 in `~/.blood`, a JDK (`JAVA_HOME`, or `mise install java@temurin-21`) and, in `ANDROID_HOME` or `~/Android/Sdk`:

```text
cmdline-tools;latest  platform-tools  emulator  build-tools;36.0.0  platforms;android-35
ndk;29.0.14206865  system-images;android-34;google_apis;x86_64
```

Versions are pinned in `tools/android.blood`. The first build clones Blood's sources into `vendor/blood`.

## How to run

```sh
./run android-emulator     # in its own terminal: creates and runs the emulator, headless, as emulator-5580
./run android              # builds build/android/apk/BloodLights.apk, installs and launches it
./run android-tap-test     # taps the corners, an edge, the centre and New game, and reads the board from screenshots
```

`--serial NAME` picks another device. It must list `arm64-v8a` in `ro.product.cpu.abilist`, because Blood only targets
arm64 on Android; the pinned x86-64 emulator image translates it.

## How it works

`android/` holds the game session over `ui.android.Surface`. `android/apk/` exports the four functions upstream's `NativeActivity`
host calls and links them with that host into `libbloodlights.so`. It is a separate package because its C needs Android, while
the tests of `android/` run on a computer. There is no Java, Kotlin, Gradle or C of ours: the tool generates the manifest and calls aapt2, zipalign and apksigner.

The game is saved in the activity's instance state, the only storage upstream's host offers. It survives going to the background and
Android killing the process there, but not Back, a force stop or a swipe out of the recent apps: the next launch starts a new game.
(iOS saves to a file.) Screen readers see nothing, because upstream's `NativeActivity` host has no accessibility bridge.

## Verified

- `blood check` and `blood lint` are clean, and all 73 tests pass on Linux.
- On the emulator: the tap test passes for New game, the four corners, an edge and the centre. The board and move count were unchanged after
  Home and return, and after the background process was killed. No crash was logged.

## Lines

| | Lines |
| --- | --- |
| Shared Blood (`lights/`, `app/`), without tests | 453 |
| Shared tests | 612 |
| Android-only Blood in the app (`android/`), without tests | 103 |
| Android commands of the build tool (`tools/android.blood`) | 345 |
| Android tests | 162 |
| Our non-Blood for Android | 0 |
| Upstream C and headers copied into the library, unmodified | 12,050 |

`./run` itself is a 6-line shell script.
