# blood-native

One app, written in [Blood](https://github.com/anomalyco/blood), running natively on iOS and Android. The idea is React Native's, with
Blood in place of JavaScript: you write the state, UI and logic once, and a thin host per platform puts it on screen. There is no
JavaScript engine and no web view; Blood compiles to arm64 and draws with Metal on iOS and Vulkan on Android.

**This is a proof of concept, not a framework yet.** It holds one app, a 5x5 Lights Out game called Blood Lights, and the two hosts it
runs on. Blood itself is pre-alpha; this repository is pinned to 0.0.25. It is not affiliated with the Blood project.

<img src="docs/android.png" width="260" alt="Blood Lights on an Android emulator: a 5x5 board of red and dark cells">

## What is shared

| Folder | Runs on | What it is | Lines of Blood |
| --- | --- | --- | --- |
| `lights/`, `app/` | both | rules, state, layout, animation | 453 |
| `host/` | iOS | window, touch, display link, accessibility, saving | 854 |
| `android/` | Android | session and the exports upstream's C host calls | 103 |
| `tools/` | your computer | the build, run and tap-test commands | |

Both platforms compile the same `lights/` and `app/` files. Tests are not counted. The hosts are not equal: iOS replaces upstream's
view controller with Blood, while Android uses upstream's C host unmodified. Drawing on both goes through upstream's native renderers
(Objective-C for Metal, C for Vulkan), which are fetched at build time and not included here.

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

Use the scripts for iOS for now: `./run sim` still links a view controller that `host/` has replaced.

**Tests**, on either system: `~/.blood/bin/blood test`

## Known gaps

- The hosts are written for this one app. A second app would have to copy and edit them.
- On Android, Back, a force stop or swiping the app away loses the game, and screen readers see nothing.
- Android has only run on an emulator. The iOS code here has not been rebuilt since the Android work was added.
