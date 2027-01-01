# How Blood Lights works on iOS and Android

The README says how to run it. This page has the design, the line counts, what was checked and what went wrong.

All of the phone app is Blood: rules, UI, animation, the entry point, touch handling and the renderer. It contains no Objective-C,
Swift, C, Java or Kotlin, ours or upstream's. The only other languages in it are the shaders, 240 lines of Metal Shading Language (MSL)
on iOS and 88 of GLSL on Android, and 159 lines of LLVM IR that replace what Android's NDK links into every library.

Earlier versions used upstream's hosts and renderers: Objective-C on iOS, C on Android. This page compares with them.

![After three taps](after-tap.png)

## Run it on iOS

You need macOS 15 or later on Apple silicon, full Xcode with an iOS simulator runtime, and Blood 0.0.29 in `~/.blood`.

```sh
./run sim --fresh   # build, install and launch in a simulator named "BloodLights POC"
./run tap-test      # drive the installed game with real touches
./run device        # compile and link for a real iPhone, unsigned
~/.blood/bin/blood pkg fetch   # once, for the pinned Blood packages
~/.blood/bin/blood test
~/.blood/bin/blood check host/ app/ lights/ tools/ text/ android/ android/host/ pack/
```

To see the game, open the Simulator app. The tap tests replace the saved game.

## How it fits together

| Package | What it does |
|---|---|
| `lights/` | The rules. Pure, with no host access. |
| `app/` | State, drawing and animation, on Blood's `ui` package. Knows nothing about iOS or Android. |
| `host/` | The iOS side: `UIApplicationMain`, scene delegate, window, view, touches, display link, accessibility, saving, and the Metal renderer with its shader. |
| `text/` | iOS only: measures and rasterises lines of text with CoreText and CoreGraphics. |
| `android/` | The parts of the Android app that need no Android, so they are tested on a computer. |
| `android/host/` | The Android app: a `NativeActivity` that draws with OpenGL ES 3. |
| `pack/` | Links the Android library, and writes and signs the APK. |
| `web/` | The browser version, on upstream's JavaScript host. |
| `tools/` | The build and test tool behind `./run`, for all platforms. It also generates `Info.plist` and the Android manifest. |

[contract.md](contract.md) has the module interfaces, [host-design.md](host-design.md) the iOS host design and [metal-design.md](metal-design.md) the
iOS renderer design. The Android host is described under [Android](#android).

## Line counts

Lines include comments and blank lines.

| Our code | Blood | Not Blood |
|---|---|---|
| Shared by both apps (`lights`, `app`) | 453 | 0 |
| iOS (`host`, `text`) | 2,307 | 240 (MSL, inside `host/shaders.blood`) |
| Android (`android`, `android/host`) | 1,604 | 88 (GLSL, inside `android/host/shaders.blood`), 159 (LLVM IR, `android/start.ll`) |
| Linker, APK writer and signer (`pack`) | 952 | 0 |
| Build tool and workspace | 1,329 | 24 (`run` and `tools/cc`, shell) |
| Web (`web`) | 145 | 23 (HTML) |
| Tests | 1,712 | 160 (`uitest/TapTests.swift`) |

Upstream code that is not Blood: none in the phone apps; the web version uses upstream's JavaScript host. On iOS, `metal_mac.m` (7,258 lines, plus 2,565 of headers and shaders) and
`BloodViewController.m` (507) are no longer used.

The remaining pieces that are not Blood:

- **The shaders** are MSL and GLSL because those are the languages Metal and OpenGL ES compile. They are strings in Blood files.
- **`run`** starts the Blood tool, so something else has to be there first.
- **`TapTests.swift`** exists because `simctl` cannot send touches. XCUITest can, and it is driven from Swift or
  Objective-C. It is not part of the app.
- **`android/start.ll`** and the two scripts in `tools/cc/` stand in for the NDK. See [Building without the NDK](#building-without-the-ndk).
- **clang drives the final iOS link**, because Blood emits only static libraries for iOS. It compiles nothing.

## What was verified on iOS

In the iOS 26.3 simulator, with touches sent by XCUITest to screen coordinates:

- Corner, edge and centre taps flip exactly the right cells and add one move.
- Tapping a cell twice restores the board.
- New game resets the count and changes the board.
- The board and move count survive a relaunch.
- A generated board was solved tap by tap to the win message. Further taps then change nothing.
- A drag does not toggle a cell.

The 122 Blood tests, for all platforms, also cover the rules, including that 500 generated boards are all solvable according to a
separate solver, and the UI at three screen sizes without a simulator.

**The renderer** was compared with upstream's on six saved boards. Whole screenshots, text included, had no
pixel that differed.

| | Blood renderer | Upstream's |
|---|---|---|
| Later launches, to the first frame | 59 to 77 ms | 63 to 89 ms |
| First launch after a reinstall | 842 to 907 ms | 923 to 979 ms |
| Simulator binary | 2.00 MB | 2.08 MB |

- **Soak:** 345 seconds of constant animation presented 15,000 frames with none dropped and no GPU errors. Memory
  stayed at 38 to 39 MB after the first minute, and the app used no CPU once idle.
- **Metal API validation** was clean with taps and with going to the background and back.
- **Failures** were forced in test copies: a dropped frame and a failed frame are drawn again, and a failed save is
  tried again at the next event.
- **Saving** happens 1 to 2 ms after the finger lifts. The move was kept in 7 of 7 runs that killed the app within a
  second of a tap, and in 5 of 5 that went to the background first.

**Not tested:** a physical iPhone, VoiceOver, Reduce Motion, a real GPU error, and a size or scale
change. Metal's separate shader validation could not run: the simulator's shader compiler crashed with it on, for
upstream's shader too.

The renderer covers only what this game draws: boxes with a border and rounded corners, and single lines of text.
Anything else, such as images, shadows or wrapped text, shows as solid magenta and is logged.

## iPhone build

`./run device` links for `ios-arm64` without signing and lists the undefined imports in `build/device/imports.txt`.

- `__ulock_wait`, reported upstream in issue #2856, does not appear in this build. The runtime uses the public
  `os_sync_wait_on_address` functions instead.
- We saw nothing that is clearly private API. This was a reading of the symbol list, not an App Store check.
- `dlsym`, `sysctl` and `_NSGetEnviron` are public, but a reviewer might ask about them.

## Android

The game runs on an x86-64 Android 14 emulator that translates arm64 code. It has not been tried on a phone.

### What to install

To build the signed APK (`./run android --build-only`): Blood 0.0.29 in `~/.blood`, and `clang`, `opt`, `llc` and `llvm-link` from one
LLVM version, tested with 22.1, on the `PATH` (Arch: `pacman -S clang llvm`). No Android SDK, NDK or JDK.

For the rest, in `ANDROID_HOME` or `~/Android/Sdk`:

| For | SDK parts |
| --- | --- |
| Installing and tapping it | `platform-tools` |
| The emulator | `cmdline-tools;latest`, `emulator`, `system-images;android-34;google_apis;x86_64`, and a JDK to create it |
| `./run android-verify` | `build-tools;36.0.0` and a JDK |

The JDK is `JAVA_HOME`, or `mise install java@temurin-21`.

The SDK versions are pinned in `tools/android.blood`.

### How to run

```sh
./run android-emulator     # in its own terminal: creates and runs the emulator, headless, as emulator-5580
./run android              # builds build/android/apk/BloodLights.apk, installs and launches it
./run android-tap-test     # taps the corners, an edge, the centre and New game, and reads the board from screenshots
./run android-verify       # Google's apksigner, zipalign and aapt2 check the APK; a changed byte must be refused
```

`--serial NAME` picks another device. It must list `arm64-v8a` in `ro.product.cpu.abilist`, because Blood only targets
arm64 on Android; the pinned x86-64 emulator image translates it.

### How it works

`android/` holds what needs no Android and is tested on a computer: the game session over `ui.android.Surface`, the finger, where text
lands, and what the host refuses to draw. `android/host/` is the app, a `NativeActivity` written in Blood. There is no Java, Kotlin,
Gradle or C.

- `host.blood`: Android's callbacks, the frame loop, saving, and the `blood_ui_*` functions `ui` calls.
- `draw.blood`, `gl.blood`, `shaders.blood`: boxes and text through EGL and OpenGL ES 3. Colours blend as linear light in an sRGB texture,
  which a last pass copies to the window.
- `text.blood`: reads the fonts and the screen's density through the asset manager. `android/font.blood` measures and paints the text.

The app calls no Java. That has a price:

- It brings its own font: four weights of Roboto, 37 KB, with the 95 printable characters of ASCII and no kerning. Any other character
  shows as an empty box.
- It ignores the setting that turns animations off, which only Java can read.
- It targets API 34. From 35 on, Android 15 draws apps under the system bars, and only Java can ask how large those are. The bars
  come from `onContentRectChanged`.

The library is built for size, which made it 39% smaller than the version with Java calls (617 KB, was 1,012 KB, both with Blood
0.0.25). With Blood 0.0.29 it is 665 KB.

#### Building without the NDK

1. Blood compiles to LLVM bitcode with the system's `clang`. `BLOOD_CC` points at `tools/cc/clang`; the `ld.lld` next to it only merges the
   bitcode into one file.
2. `android/start.ll` is added. It replaces the NDK's start file (`atexit`, `pthread_atfork`, unloading) and the thread-local storage from its
   compiler runtime. It is LLVM IR because Blood's own functions use thread-local storage on entry.
3. The system's `opt` and `llc` make one arm64 object, with the tiny code model.
4. `pack/elf.blood` links it. It supports what this object needs and refuses anything else by name. The tiny code model keeps the library
   under 1 MB, and avoids `adrp`, the instruction that needs a linker workaround on the Cortex-A53 (erratum 843419).

`android/imports.txt` lists the system functions the app may use. Building fails when one is missing from it; the list was checked once against
the API 28 libraries in NDK 29. Add a function there only if Android 9 has it: a wrong entry shows only when the app starts.

The files in `android/fonts/` come from the Roboto 3.005 in Android 14 (Apache License 2.0, `LICENSE.txt`). For each weight:

```sh
fonttools varLib.instancer --remove-overlaps -o w.ttf Roboto-Regular.ttf wght=400 wdth=100 ital=0
pyftsubset w.ttf --unicodes=U+0020-007E --no-hinting --layout-features= --notdef-outline \
  --drop-tables+=GPOS,GSUB,GDEF,STAT,name,post,OS/2,gasp,DSIG --output-file=roboto-400.ttf
```

The host draws rounded boxes with borders and single lines of text. Anything else (shadows, clips, images, icons, moving text) is logged
and turns the window magenta.

Measuring text must not allocate: `ui` lays out under a zero allocation budget, which also covers the functions it calls.

`pack/` writes the APK: the binary manifest, the zip with the library on a 16 KB boundary, and an APK Signature Scheme v2 signature
(ECDSA P-256 with SHA-256). There is no resource table, because the manifest only refers to the system's resources. The signature
and certificate come from Blood's `tls` package, which calls itself pre-alpha and unaudited: **use this for debug builds only**.
The key is 32 random bytes in `build/android/debug.key`, readable by its owner only and ignored by git. Deleting it makes a new key,
and Android then refuses to update an installed copy: use `./run android --fresh`.

The game is saved to `game.blt` in the app's private storage after every change, so it survives Back, a swipe out of the recent apps and
a force stop. The app stays in portrait. Screen readers see nothing: the host has no accessibility bridge, and neither has upstream's.

### Verified

Without the NDK, on the x86-64 emulator with Android 14:

- The APK builds with `ANDROID_HOME` pointing nowhere. The tap test, `apksigner`, `zipalign` and the changed-byte check pass.
- Below the status bar no pixel differs from the NDK's build, also after 75 reopenings. Memory levels off at the same 15 MB.
- A separate decoder, in Python, found all 7,809 relocations of the object correct in the library, and the 255 left for the loader.

Without Java calls, built with the NDK, on the x86-64 emulator with Android 14:

- `blood check` is clean and the 94 tests that run on Linux pass. The tap test, `apksigner`, `zipalign` and the changed-byte check pass.
- Against the version with Java calls, the board has no pixel that differs. Text looks the same; its edges differ slightly.
- The screen is identical after Back, Home, a force stop, the screen going off and a density change. It adapts to three-button navigation.
- Memory is steady over 540 taps and levels off over 75 reopenings, as before.

Not tested: a phone, Android 15 or later, a display cutout.

The version with Java calls. No JNI, EGL or OpenGL error was logged by its final build.

- `blood check` and `blood lint` are clean, and all 90 tests it had passed on Linux.
- The APK builds from a fresh clone. `apksigner verify`, `zipalign -c -P 16` and `aapt2 dump` accept it, and both `apksigner` and the
  emulator refuse it after one byte is changed.
- The tap test passes for New game, the four corners, an edge and the centre. It failed once, at New game, on an earlier build and did not
  fail again in 21 later runs; the cause is unknown.
- The screen is identical, pixel for pixel, after Back, Home, a kill in the background, a force stop, a swipe away, the screen going off,
  a rotation and a density change.
- Seven minutes of taps: 9,677 frames, none dropped, native memory steady at 14 MB.
- Against upstream's C host , with the same board and without insets: text differs by at most 1 of 255 levels. 417 of
  2.4 million pixels, on the edges of boxes, differ by more than 8, at most by 34. The C host ignores the insets, so its board sits higher.

## Limits and surprises in Blood

We hit no bug that stopped the project. These needed a workaround. We found them in Blood 0.0.25 and kept the workarounds; whether
0.0.29 still needs each of them is not checked.

| Limit | What we did |
|---|---|
| `main` is a reserved export name (`invalid @export symbol name`). | Export `blood_app_main` and link with `-Wl,-e,_blood_app_main`. |
| `objc.add_method` needs `std.Unsafe`, "which an external dependency may never hold", so a fetched `objc` package cannot add methods. | Bind `class_addMethod` in `host/uikit.blood`. |
| A package's exports are linked into its macOS test binary, so tests fail with `Undefined symbols: _OBJC_CLASS_$_UIWindow, _UIApplicationMain`. | Keep the host in its own package. |
| A trap stops only at a C boundary. | Call the game through one C function, then read `blood_last_trap_code`. A trap in a drawing callback or while saving is not logged. |
| Text in a box taller than 2.2 times its font size moves to the top, without a warning. | Set `text_trim: .Cap` on the button. |
| A button's accessibility label is always its drawn text. | Draw the cell names fully transparent. |
| Upstream's layout measures text under `@budget(max_heap_allocs: 0)`, and our callbacks inherit it (`heap_budget_exceeded`). | Reserve the font cache at start-up and allocate nothing while measuring. |
| `pkg/objc` as a dependency makes a bare `blood check` refuse 7 of its own definitions: it "needs `std.Unsafe`, which an external dependency may never hold". | Check our folders by path. We do not use those definitions. |
| A trap in a Metal completion handler ends the app, because it runs on Metal's thread. | The handler only signals that the frame is done. |
| There are no imports, so names are written in full. | Accept the wordy host code. |
| Blood 0.0.26 changed `TextRun.size_milli` from 1/16 to 1/64 of a point, and the compiler cannot notice. | `text.SIZE_UNITS` holds the unit. |

One is Apple's: `objc_getProtocol("UIApplicationDelegate")` returns nil on iOS 26.3, so the delegate class does not
declare that protocol.

If iOS has no free screen buffer, drawing can block the app for up to a second. Upstream's renderer has the same limit.

`simctl launch` sometimes hung or timed out when the Mac was very busy. Restarting that simulator fixed it.
