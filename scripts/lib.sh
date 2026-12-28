# Shared by run-sim.sh and build-device.sh. Source it; it does nothing by itself.
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
BLOOD="$HOME/.blood/bin/blood"
BLOOD_VERSION=0.0.25
VENDOR="$ROOT/vendor/blood"
APP_NAME=BloodLights
BUNDLE_ID=dev.local.bloodlights

say() { printf '==> %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

# require_tools SDK
require_tools() {
    [ -x "$BLOOD" ] || die "Blood is not installed at $BLOOD. Install version $BLOOD_VERSION (https://github.com/anomalyco/blood)."
    local have
    have=$("$BLOOD" --version) || die "$BLOOD does not run."
    case "$have" in
        "blood $BLOOD_VERSION"|"blood $BLOOD_VERSION "*) ;;
        *) die "This project needs blood $BLOOD_VERSION, found: $have" ;;
    esac
    xcrun --sdk "$1" --show-sdk-path >/dev/null 2>&1 ||
        die "The $1 SDK is missing. Install full Xcode and select it with xcode-select."
}

# The Metal renderer source must match the compiler version.
require_vendor() {
    if [ ! -d "$VENDOR" ]; then
        say "Cloning Blood v$BLOOD_VERSION sources"
        git clone --quiet --depth 1 --branch "v$BLOOD_VERSION" https://github.com/anomalyco/blood "$VENDOR"
    fi
    [ -f "$VENDOR/pkg/ui/mac/metal_mac.m" ] || die "$VENDOR is incomplete. Delete it and run again."
}

# build_app BLOOD_TARGET CLANG_TARGET SDK OUT_DIR: writes OUT_DIR/BloodLights.app
build_app() {
    local blood_target=$1 clang_target=$2 sdk=$3 out=$4
    local ui="$VENDOR/pkg/ui" app="$4/$APP_NAME.app"
    mkdir -p "$out"
    say "Building the Blood static library for $blood_target"
    (cd "$ROOT" && "$BLOOD" build bloodhost --emit staticlib --target "$blood_target" \
        -o "$out/libbloodapp.a")
    say "Compiling the Metal renderer and linking"
    rm -rf "$app"
    mkdir -p "$app"
    xcrun --sdk "$sdk" clang -std=c23 -fobjc-arc -O2 -Wall -Wextra -Werror -target "$clang_target" \
        -I "$ui" -I "$ui/mac" -Wl,-e,_blood_app_main "$ui/mac/metal_mac.m" "$out/libbloodapp.a" \
        -framework UIKit -framework Metal -framework QuartzCore -framework CoreText -framework CoreGraphics \
        -framework ImageIO -framework UniformTypeIdentifiers -framework CoreVideo -framework IOSurface \
        -o "$app/$APP_NAME"
    cp "$ROOT/host/Info.plist" "$app/Info.plist"
}
