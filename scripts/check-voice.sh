#!/bin/sh
# Lets the Mac speak some commands and checks that the voice shim writes them down. Needs no microphone.
# With sound files as arguments it prints what it understood in those instead.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$here/build"
clang -fobjc-arc -Wall -mmacosx-version-min=15.0 -o "$here/build/check-voice" "$here/packages/mac/check/voice.m" \
    -framework AVFoundation -framework Foundation -framework Speech
work=$(mktemp -d "$here/build/voice.XXXXXX")
trap 'rm -rf "$work"' EXIT
# The phrases of the default commands, as the app hands them over.
sed -n 's/.*phrases: "\([^"]*\)", buttons.*/\1/p' "$here/packages/ride/voice.blood" | tr ',' '\n' | sed 's/^ *//' > "$work/phrases.txt"
if [ $# -gt 0 ]; then "$here/build/check-voice" en-US "$work/phrases.txt" "$@" 2>/dev/null; exit; fi

"$here/build/check-voice"
for said in "fuck off" "pick up" "bunny hop" "get off" "slow down" "look back" "ring ring" "middle finger"; do
    say -v Samantha -o "$work/$said.aiff" "$said"
done
# Side by side, as each takes as long as it is spoken.
for part in '[a-g]' '[h-o]' '[p-z]'; do "$here/build/check-voice" en-US "$work/phrases.txt" "$work"/$part*.aiff > "$work/$part.out" 2>/dev/null & done
wait
cat "$work"/*.out > "$work/out.txt"
if [ "$(wc -l < "$work/out.txt")" -ne 8 ]; then cat "$work/out.txt"; echo FAILED; exit 1; fi
missed=$(tr '[:upper:]' '[:lower:]' < "$work/out.txt" | awk -F '\t' '{ found = 0; for (i = 2; i < NF; i++) if ($i == $1) found = 1; if (!found) print $1 }')
if [ -n "$missed" ]; then echo "Not understood: $missed"; echo FAILED; exit 1; fi
echo "Commands understood: $(wc -l < "$work/out.txt" | tr -d ' ')"
echo ok
