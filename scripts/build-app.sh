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

# Signing with the same certificate each time is how macOS knows an update is the same app and keeps its permissions.
# See docs/signing.md. Without the certificate the app is signed ad hoc, and macOS asks again after each update.
keys=${LEONIDARYDER_SIGNING:-$HOME/.leonidaryder-signing}
if [ -f "$keys/signing.keychain-db" ] && [ -f "$keys/certificate.pem" ]; then
    leaf=$(/usr/bin/openssl x509 -in "$keys/certificate.pem" -noout -fingerprint -sha1 | sed 's/.*=//; s/://g')
    # Through standard input, so that the password is not in the list of running programs.
    printf 'unlock-keychain -p %s "%s"\n' "$(cat "$keys/keychain-password.txt")" "$keys/signing.keychain-db" | security -i > /dev/null
    codesign --force --keychain "$keys/signing.keychain-db" --sign "$leaf" --timestamp=none \
        "-r=designated => identifier \"com.peerrich.LeonidaRyder\" and certificate leaf = H\"$leaf\"" "$app"
else
    echo "No signing certificate in $keys: signing ad hoc." >&2
    codesign --force --sign - "$app"
fi
codesign --verify --deep --strict "$app"
codesign --display --requirements - "$app" 2> /dev/null
ditto -c -k --keepParent "$app" "$zip"
echo "Built: $app"
echo "Built: $zip"
