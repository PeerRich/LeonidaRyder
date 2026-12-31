#!/bin/sh
# Installs the pinned Blood toolchain into .toolchain/ inside this repository. No sudo, nothing outside it.
# Usage: scripts/bootstrap.sh [path to an already downloaded blood-<version>-macos-arm64.tar.gz]
set -eu
VERSION=0.0.28
SHA256=67037f4b13d6e8eacfd9f320dac2a02f9f6fe393263bed06d02ba281db2d9ee1
ARCHIVE="blood-$VERSION-macos-arm64.tar.gz"
URL="https://github.com/anomalyco/blood/releases/download/v$VERSION/$ARCHIVE"

if [ "$(uname -s)-$(uname -m)" != "Darwin-arm64" ]; then
    echo "LeonidaRyder needs a Mac with Apple silicon." >&2
    exit 1
fi

root=$(cd "$(dirname "$0")/.." && pwd)
target="$root/.toolchain/blood-$VERSION"
if [ -x "$target/blood" ]; then
    echo "Blood $VERSION is already installed: $target/blood"
    exit 0
fi

mkdir -p "$root/.toolchain"
work=$(mktemp -d "$root/.toolchain/install.XXXXXX")
trap 'rm -rf "$work"' EXIT
if [ $# -gt 0 ]; then
    cp "$1" "$work/$ARCHIVE"
else
    curl --fail --location --silent --show-error --output "$work/$ARCHIVE" "$URL"
fi
echo "$SHA256  $work/$ARCHIVE" | shasum -a 256 --check --quiet
mkdir "$work/blood"
tar -xzf "$work/$ARCHIVE" -C "$work/blood"
mv "$work/blood" "$target"
echo "Installed: $target/blood"
