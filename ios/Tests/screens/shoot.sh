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
shot home 25
shot home-glass 20 -look glass
shot explore 22 -openScreen explore
shot now 12 -openScreen now
shot now-light 12 -openScreen now -theme 1
shot now-vinyl 12 -openScreen now -look vinyl
shot now-glass 12 -openScreen now -look glass
shot now-minimal 12 -openScreen now -look minimal
shot lyrics 18 -openScreen lyrics
shot lyrics-full 18 -openScreen lyricsFull
shot queue 12 -openScreen queue
shot settings 10 -openScreen settings
exit 0
