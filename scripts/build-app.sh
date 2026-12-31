#!/bin/sh
# Builds build/LeonidaRyder.app and build/LeonidaRyder-macos-arm64.zip.
# Usage: scripts/build-app.sh
# Set LEONIDARYDER_BIN to the path of a finished executable to bundle that instead of compiling.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
bin=${LEONIDARYDER_BIN:-}
app="$root/build/LeonidaRyder.app"
zip="$root/build/LeonidaRyder-macos-arm64.zip"
plist="$root/packaging/Info.plist"

"$root/scripts/bootstrap.sh"
version=$(sed -n 's/^VERSION=//p' "$root/scripts/bootstrap.sh")
blood="$root/.toolchain/blood-$version"

mkdir -p "$root/build"
work=$(mktemp -d "$root/build/app.XXXXXX")
trap 'rm -rf "$work"' EXIT

if [ -z "$bin" ]; then
    bin="$work/LeonidaRyder"
    (cd "$root" && PATH="$blood:$PATH" blood build app.main -o "$bin" --release)
fi

needs=$(vtool -show-build "$bin" | awk '$1 == "minos" { print $2 }')
says=$(plutil -extract LSMinimumSystemVersion raw "$plist")
if [ "$needs" != "$says" ]; then
    echo "The executable needs macOS $needs, but Info.plist says $says." >&2
    exit 1
fi

rm -rf "$app" "$zip"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 755 "$bin" "$app/Contents/MacOS/LeonidaRyder"
cp "$plist" "$app/Contents/Info.plist"
cp "$root/packaging/AppIcon.icns" "$root/LICENSE" "$root/NOTICE" "$app/Contents/Resources/"
# Blood's runtime and standard library are inside the executable; its licence asks for this.
cp "$blood/LICENSE" "$app/Contents/Resources/LICENSE-blood"
cp "$blood/THIRD-PARTY-NOTICES.md" "$blood/UNICODE-LICENSE.txt" "$app/Contents/Resources/"

codesign --force --deep --sign - "$app"
codesign --verify --deep --strict "$app"
ditto -c -k --keepParent "$app" "$zip"
echo "Built: $app"
echo "Built: $zip"
