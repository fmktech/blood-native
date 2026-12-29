# blood-native

One app, written in [Blood](https://github.com/anomalyco/blood), running on iOS, Android and the web. The idea is React Native's, with
Blood in place of JavaScript: you write the state, UI and logic once, and a thin host per platform puts it on screen. On phones there is no
JavaScript engine and no web view: Blood compiles to arm64 and draws with Metal on iOS and OpenGL ES on Android. For browsers it compiles
to WebAssembly.

**This is a proof of concept, not a framework yet.** It holds one app, a 5x5 Lights Out game called Blood Lights, and the three hosts it
runs on. Blood itself is pre-alpha; this repository is pinned to 0.0.25. It is not affiliated with the Blood project.

[![Blood Lights being played on an iOS simulator, an Android emulator and in a browser, side by side](docs/video/ios-android-web.gif)](docs/video/ios-android-web.mp4)

The same `lights/` and `app/` code on all three. Boards differ because each game starts at random. Click for the full-size video.

**The video shows an earlier build.** It was made when the phone apps still used upstream's Objective-C and C hosts and renderers, and the
APK was made with Android's SDK and NDK. The game is the same; what runs it on phones has since been replaced as described below.

## What is shared

| Folder | Runs on | What it is | Lines of Blood |
| --- | --- | --- | --- |
| `lights/`, `app/` | all three | rules, state, layout, animation | 453 |
| `host/`, `text/` | iOS | window, touch, accessibility, saving, text and the Metal renderer | 2,307 |
| `android/` | Android | activity, touch, saving, text and the OpenGL ES renderer | 1,604 |
| `web/` | browsers | the WebAssembly exports upstream's JavaScript host calls, plus a 23-line HTML page | 145 |
| `pack/` | your computer | links the Android library, writes and signs the APK | 952 |
| `tools/` | your computer | the build, run and tap-test commands | |

Every platform compiles the same `lights/` and `app/` files. Tests are not counted. On phones the host and the renderer are Blood too:
the apps contain no Objective-C, Swift, C, Java or Kotlin, only the shaders (328 lines) and, on Android, 159 lines of LLVM IR. The web version
still uses upstream's JavaScript host and renderer, which are fetched at build time.

## An APK without Android's tools

`./run android --build-only` makes a signed, installable APK of about 670 KB with no Android SDK, NDK, Gradle or JDK:

1. Blood and the system's LLVM compile the game to one arm64 object.
2. `pack/` links it into the library Android loads, writes the manifest and the zip, and signs them. That is all Blood.

The app calls no Java and brings its own fonts. The SDK is only needed for `adb` and the emulator. The signing code is an unaudited package, so
use the APK for test installs only.

[docs/details.md](docs/details.md) explains how it works, what was measured and which limits of Blood we met.

## Run it

You need Blood 0.0.25 in `~/.blood`.

**Android** (tested on Linux). Building needs LLVM 22's `clang`, `opt`, `llc` and `llvm-link` on the `PATH`. The emulator and `adb` come from
the Android SDK; see [what to install](docs/details.md#what-to-install).

```sh
./run android --build-only   # writes build/android/apk/BloodLights.apk
./run android-emulator       # in its own terminal
./run android
./run android-tap-test
```

**iOS** (macOS 15 or later on Apple silicon, with full Xcode):

```sh
./run sim --fresh
./run tap-test
```

**Web** (needs a `wasm-ld` that matches your clang; on Linux the Android NDK's pair is used when installed):

```sh
./run web                 # http://localhost:8737
```

**Tests:** `~/.blood/bin/blood test`. On Linux it refuses the 13 tests that need Apple's text system.

## Known gaps

- The hosts are written for this one app. A second app would have to copy and edit them.
- On Android, screen readers see nothing, the setting that turns animations off is ignored, and text is limited to ASCII.
- The web version does not save the game: reloading the page starts a new one. It was tested in Chromium only.
- iOS and Android have only run in a simulator and an emulator, not on phones.

## License

[MIT](LICENSE), except the Roboto fonts in `android/fonts/`, which are under the [Apache License 2.0](android/fonts/LICENSE.txt). Blood and its
browser host are downloaded at build time and keep their own licence.
