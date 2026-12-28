#!/usr/bin/env bash
# Builds Blood Lights and runs it in its own simulator.
#   --build-only  stop after building build/sim/BloodLights.app
#   --fresh       uninstall first, so the game starts without saved state
# Set BLOODLIGHTS_DEVICE to use a simulator with another name.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

DEVICE_NAME="${BLOODLIGHTS_DEVICE:-BloodLights POC}"
build_only=0 fresh=0
for arg in "$@"; do
    case "$arg" in
        --build-only) build_only=1 ;;
        --fresh) fresh=1 ;;
        *) die "unknown option $arg (use --build-only or --fresh)" ;;
    esac
done

# Newest installed iOS runtime.
find_runtime() {
    xcrun simctl list runtimes available |
        sed -nE 's/^iOS ([0-9.]+) .*(com\.apple\.CoreSimulator\.SimRuntime\.iOS-[0-9-]+).*/\1 \2/p' |
        sort -t. -k1,1n -k2,2n | tail -1 | cut -d' ' -f2
}

find_device() {
    xcrun simctl list devices available |
        sed -nE "s/^ *$DEVICE_NAME \(([0-9A-F-]{36})\).*/\1/p" | head -1
}

# Tries likely phones first, then every iPhone type Xcode knows; the runtime rejects unsupported ones.
create_device() {
    local type udid
    while IFS= read -r type; do
        # simctl prints some errors on stdout, so only pass on the output of a success.
        udid=$(xcrun simctl create "$DEVICE_NAME" "$type" "$1" 2>/dev/null) && echo "$udid" && return 0
    done < <(
        printf 'com.apple.CoreSimulator.SimDeviceType.iPhone-%s\n' 17 16 15
        xcrun simctl list devicetypes | sed -nE 's/^iPhone.*\((com\.apple[^)]*)\)$/\1/p'
    )
    return 1
}

require_tools iphonesimulator
runtime=$(find_runtime)
[ -n "$runtime" ] || die "No iOS simulator runtime is installed. Add one in Xcode > Settings > Components (several GB)."
require_vendor

out="$ROOT/build/sim"
build_app ios-sim-arm64 arm64-apple-ios17.4-simulator iphonesimulator "$out"
say "Built $out/$APP_NAME.app"
[ "$build_only" = 0 ] || exit 0

# Always address the simulator by UDID: `booted` could be somebody else's.
udid=$(find_device)
if [ -z "$udid" ]; then
    say "Creating simulator \"$DEVICE_NAME\""
    udid=$(create_device "$runtime") || die "No iPhone type works with $runtime."
fi
say "Booting $udid"
xcrun simctl bootstatus "$udid" -b >/dev/null
if [ "$fresh" = 1 ]; then xcrun simctl uninstall "$udid" "$BUNDLE_ID"; fi
xcrun simctl install "$udid" "$out/$APP_NAME.app"
launched=$(xcrun simctl launch --terminate-running-process "$udid" "$BUNDLE_ID")
echo "UDID: $udid"
echo "PID:  ${launched##*: }"
