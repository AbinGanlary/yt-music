#!/bin/bash
# Screenshots of the app in the simulator, for checking the design. Usage: shoot.sh <simulator udid> <YTMusic.app> <out dir>
# "openScreen" is only read by debug builds; the other values are ordinary settings given as launch arguments.
set -uo pipefail
U=$1; APP=$2; OUT=$3; HERE=$(cd "$(dirname "$0")" && pwd)
ID=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$APP/Info.plist")
mkdir -p "$OUT"
xcrun simctl boot "$U" 2>/dev/null; xcrun simctl bootstatus "$U" -b >/dev/null
xcrun simctl install "$U" "$APP"
PLAY="<$(xxd -p "$HERE/lastPlayback.json" | tr -d '\n')>"
shot() { # name, seconds to wait, launch arguments
  local name=$1 wait=$2; shift 2
  xcrun simctl terminate "$U" "$ID" 2>/dev/null
  xcrun simctl launch "$U" "$ID" -lastPlayback "$PLAY" "$@" >/dev/null || echo "launch failed: $name"
  sleep "$wait"
  xcrun simctl io "$U" screenshot "$OUT/$name.png" >/dev/null 2>&1 || echo "no picture: $name"
}
shot home 30
shot home-glass 20 -look glass
shot library 12 -openScreen library
shot mix 20 -openScreen mix
shot explore 22 -openScreen explore
shot now 12 -openScreen now
shot now-vinyl 12 -openScreen now -look vinyl
shot lyrics-full 18 -openScreen lyricsFull
shot look 8 -openScreen settings
exit 0
