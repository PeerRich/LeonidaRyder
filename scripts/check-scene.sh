#!/bin/sh
# Measures what looking at a game picture costs, without a PS5. With picture files as arguments it prints their prints.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$here/build"
clang -O2 -fobjc-arc -Wall -mmacosx-version-min=15.0 -o "$here/build/check-scene" "$here/packages/mac/check/scene.m" \
    -framework AppKit -framework CoreVideo -framework Foundation -framework Vision
"$here/build/check-scene" "$@"
