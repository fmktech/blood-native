# blood-native

One app, written in [Blood](https://github.com/anomalyco/blood), running on iOS, Android and the web. The idea is React Native's, with
Blood in place of JavaScript: you write the state, UI and logic once, and a thin host per platform puts it on screen. On phones there is no
JavaScript engine and no web view: Blood compiles to arm64 and draws with Metal on iOS and Vulkan on Android. For browsers it compiles
to WebAssembly.

**This is a proof of concept, not a framework yet.** It holds one app, a 5x5 Lights Out game called Blood Lights, and the three hosts it
runs on. Blood itself is pre-alpha; this repository is pinned to 0.0.25. It is not affiliated with the Blood project.

[![Blood Lights being played on an iOS simulator, an Android emulator and in a browser, side by side](docs/video/ios-android-web.gif)](docs/video/ios-android-web.mp4)

The same `lights/` and `app/` code on all three. Boards differ because each game starts at random. Click for the full-size video.

## What is shared

| Folder | Runs on | What it is | Lines of Blood |
| --- | --- | --- | --- |
| `lights/`, `app/` | all three | rules, state, layout, animation | 453 |
| `host/` | iOS | window, touch, display link, accessibility, saving | 854 |
| `android/` | Android | session and the exports upstream's C host calls | 103 |
| `web/` | browsers | the WebAssembly exports upstream's JavaScript host calls, plus a 23-line HTML page | 145 |
| `tools/` | your computer | the build, run and tap-test commands | |

Every platform compiles the same `lights/` and `app/` files. Tests are not counted. The hosts are not equal: iOS replaces upstream's
view controller with Blood, while Android and the web use upstream's hosts unmodified (C and JavaScript). Drawing goes through upstream's
renderers (Objective-C for Metal, C for Vulkan, JavaScript for WebGPU or canvas), which are fetched at build time and not included here.

## Run it

You need Blood 0.0.25 in `~/.blood`.

**Android** (Linux with KVM is what was tested; see [docs/android.md](docs/android.md) for the SDK packages):

```sh
./run android-emulator    # in its own terminal
./run android
./run android-tap-test
```

**iOS** (Apple silicon Mac with full Xcode):

```sh
scripts/run-sim.sh
scripts/tap-test.sh
```

If Blood reports `dlopen refused` for an Intel Homebrew LLVM, set `BLOOD_CC="$(xcrun -f clang)"`. Use the scripts for iOS for now: `./run sim` still links a view controller that `host/` has replaced.

**Web** (needs a `wasm-ld` that matches your clang; on Linux the Android NDK's pair is used when installed):

```sh
./run web                 # http://localhost:8737
```

**Tests**, on either system: `~/.blood/bin/blood test`

## Known gaps

- The hosts are written for this one app. A second app would have to copy and edit them.
- On Android, Back, a force stop or swiping the app away loses the game, and screen readers see nothing.
- The web version does not save the game: reloading the page starts a new one. It was tested in Chromium only.
- iOS and Android have only run in a simulator and an emulator, not on phones.

## License

[MIT](LICENSE). Blood and its platform hosts are downloaded at build time and keep their own licence.
