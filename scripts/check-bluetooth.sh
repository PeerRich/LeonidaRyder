#!/bin/sh
# Runs the Bluetooth shim on a stand-in radio with a bike that another app is connected to. Needs no Bluetooth.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$here/build"
clang -O1 -fobjc-arc -Wall -mmacosx-version-min=15.0 -o "$here/build/check-bluetooth" "$here/packages/mac/check/bluetooth.m" \
    -framework AppKit -framework CoreBluetooth -framework Foundation
"$here/build/check-bluetooth"
