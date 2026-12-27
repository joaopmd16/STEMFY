#!/bin/sh
# Runs the built app on the simulator $1 and copies what it drew into $2, with some whole screenshots, whose glass is as the system draws it.
set -e
cd "$(dirname "$0")"
mkdir -p "$2"
xcrun simctl install "$1" build/StemDeck.app
xcrun simctl launch --console-pty "$1" com.stemfy.stemdeck -AppleLanguages "(pt-BR)" > "$2/log.txt" 2>&1 &
sleep 15
for shot in 1 2 3 4 5 6 7 8 9 10 11 12; do
    xcrun simctl io "$1" screenshot --type=jpeg "$2/screen-$shot.jpg" >/dev/null 2>&1 || true
    sleep 1.2
done
# Until it says that it is through: a simulator just started can take minutes for it.
n=0; until grep -q "deck: done" "$2/log.txt" || [ $n -ge 240 ]; do sleep 1; n=$((n + 1)); done
cp "$(xcrun simctl get_app_container "$1" com.stemfy.stemdeck data)"/Documents/*.jpg "$2/"
xcrun simctl terminate "$1" com.stemfy.stemdeck || true
grep "deck:" "$2/log.txt" || true
ls "$2" | wc -l
