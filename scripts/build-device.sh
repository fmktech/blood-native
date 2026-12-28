#!/usr/bin/env bash
# Compiles and links Blood Lights for a real iPhone, unsigned, and lists what the binary imports.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
[ $# -eq 0 ] || die "this script takes no options"

require_tools iphoneos
require_vendor
out="$ROOT/build/device"
build_app ios-arm64 arm64-apple-ios17.4 iphoneos "$out"
xcrun nm -u "$out/$APP_NAME.app/$APP_NAME" | sort -u > "$out/imports.txt"
say "Linked $out/$APP_NAME.app (unsigned)"
say "$(wc -l < "$out/imports.txt" | tr -d ' ') imports listed in $out/imports.txt"
