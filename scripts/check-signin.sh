#!/bin/sh
# Checks that the sign-in window notices the address a sign-in ends at. Shows a window for a moment.
set -eu
cd "$(dirname "$0")/.."
mkdir -p build
clang -fobjc-arc -Wall -mmacosx-version-min=15.0 -o build/check-signin \
    packages/mac/check/signin.m packages/mac/shim/signin.m -framework AppKit -framework WebKit
build/check-signin
