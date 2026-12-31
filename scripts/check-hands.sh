#!/bin/sh
# Runs the webcam shim's hand detection without a camera: on an empty picture, or on picture files given as arguments.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$here/build"
clang -fobjc-arc -Wall -mmacosx-version-min=15.0 -o "$here/build/check-hands" "$here/packages/mac/check/hands.m" \
    -framework AppKit -framework AVFoundation -framework CoreMedia -framework CoreVideo -framework Vision
"$here/build/check-hands" "$@"
