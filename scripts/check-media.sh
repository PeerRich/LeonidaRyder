#!/bin/sh
# Checks the video and audio shims with freshly encoded H.264, H.265 and Opus.
set -eu
cd "$(dirname "$0")/.."
mkdir -p build
clang -fobjc-arc -Wall -mmacosx-version-min=15.0 -o build/check-media \
    packages/mac/check/media.m packages/mac/shim/video.m packages/mac/shim/audio.m packages/mac/shim/scene.m \
    -framework AVFoundation -framework CoreMedia -framework CoreVideo -framework Foundation -framework VideoToolbox -framework Vision -framework CoreGraphics
build/check-media
