#!/usr/bin/env bash
# Taps the installed Blood Lights app with real touches (XCUITest) and checks the board.
#   tap-test.sh [UDID]   default: the simulator named "BloodLights POC"
# There is no Xcode project: swiftc builds the test bundle, and a copy of Xcode's own
# XCTRunner.app hosts it. Log and screenshots go to build/uitest/.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

udid=${1:-$(xcrun simctl list devices available |
    sed -nE 's/^ *BloodLights POC \(([0-9A-F-]{36})\).*/\1/p' | head -1)}
[ -n "$udid" ] || die "No \"BloodLights POC\" simulator. Run scripts/run-sim.sh first."
xcrun simctl bootstatus "$udid" -b >/dev/null
xcrun simctl get_app_container "$udid" "$BUNDLE_ID" >/dev/null 2>&1 ||
    die "$BUNDLE_ID is not installed on $udid. Run scripts/run-sim.sh first."

out="$ROOT/build/uitest"
dev="$(xcode-select -p)/Platforms/iPhoneSimulator.platform/Developer"
runner="$out/TapTests-Runner.app"
bundle="$runner/PlugIns/TapTests.xctest"
rm -rf "$out"
mkdir -p "$out"
cp -R "$dev/Library/Xcode/Agents/XCTRunner.app" "$runner"
mkdir -p "$bundle"

set_plist() { plutil -replace "$2" -string "$3" "$1"; }
set_plist "$runner/Info.plist" CFBundleIdentifier "$BUNDLE_ID.uitest.runner"
set_plist "$runner/Info.plist" CFBundleExecutable TapTests-Runner
set_plist "$runner/Info.plist" CFBundleName TapTests-Runner
mv "$runner/XCTRunner" "$runner/TapTests-Runner"
plutil -create xml1 "$bundle/Info.plist"
set_plist "$bundle/Info.plist" CFBundleIdentifier "$BUNDLE_ID.uitest"
set_plist "$bundle/Info.plist" CFBundleExecutable TapTests
set_plist "$bundle/Info.plist" CFBundlePackageType BNDL

say "Building the tests"
xcrun --sdk iphonesimulator swiftc -swift-version 5 -j2 -target arm64-apple-ios17.4-simulator \
    -module-name TapTests -emit-library -Xlinker -bundle -module-cache-path "$out/modules" \
    -F "$dev/Library/Frameworks" -I "$dev/usr/lib" -L "$dev/usr/lib" -framework XCTest \
    "$ROOT/uitest/TapTests.swift" -o "$bundle/TapTests"
codesign --force --sign - "$bundle" 2>/dev/null
codesign --force --sign - "$runner" 2>/dev/null

# xcodebuild insists on a UITargetAppPath. The runner stands in for it, so that the installed app
# is left alone; the tests address the app by bundle id.
cat >"$out/TapTests.xctestrun" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>TapTests</key><dict>
<key>IsUITestBundle</key><true/>
<key>IsXCTRunnerHostedTestBundle</key><true/>
<key>TestHostBundleIdentifier</key><string>$BUNDLE_ID.uitest.runner</string>
<key>TestHostPath</key><string>__TESTROOT__/TapTests-Runner.app</string>
<key>UITargetAppPath</key><string>__TESTROOT__/TapTests-Runner.app</string>
<key>TestBundlePath</key><string>__TESTHOST__/PlugIns/TapTests.xctest</string>
<key>TestingEnvironmentVariables</key><dict>
<key>DYLD_FRAMEWORK_PATH</key><string>__PLATFORMS__/iPhoneSimulator.platform/Developer/Library/Frameworks</string>
<key>DYLD_LIBRARY_PATH</key><string>__PLATFORMS__/iPhoneSimulator.platform/Developer/usr/lib</string>
<key>SHOT_DIR</key><string>$out</string>
</dict></dict></dict></plist>
PLIST

say "Running on $udid (log: $out/test.log)"
status=0
xcodebuild test-without-building -xctestrun "$out/TapTests.xctestrun" -destination "id=$udid" \
    -derivedDataPath "$out/derived" -resultBundlePath "$out/result.xcresult" \
    -parallel-testing-enabled NO -jobs 2 >"$out/test.log" 2>&1 || status=$?
grep -E "error: |^Test Case .*(passed|failed)|Executed [0-9]+ test" "$out/test.log" | sort -u || true
passed=$(grep -cE "^Test Case .* passed" "$out/test.log" || true)
expected=$(grep -cE "^ *func test" "$ROOT/uitest/TapTests.swift")
echo "$passed of $expected tests passed"
[ "$status" = 0 ] || { tail -20 "$out/test.log" >&2; die "xcodebuild exited with $status"; }
[ "$passed" = "$expected" ] || die "Not every test ran."
