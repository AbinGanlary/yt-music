#!/bin/bash
# Screenshots of the app in the simulator, for checking the design. Usage: shoot.sh <simulator udid> <YTMusic.app> <out dir>
# "openScreen" is only read by debug builds; the other values are ordinary settings given as launch arguments.
set -uo pipefail
U=$1; APP=$2; OUT=$3; HERE=$(cd "$(dirname "$0")" && pwd)
ID=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$APP/Info.plist")
mkdir -p "$OUT"
xcrun simctl boot "$U" 2>/dev/null; xcrun simctl bootstatus "$U" -b >/dev/null
xcrun simctl install "$U" "$APP"
DEMO="$OUT/../demo"; python3 "$HERE/demo.py" "$DEMO"          # invented songs and covers, so no real artwork is shown
hex() { echo "<$(xxd -p "$DEMO/$1.json" | tr -d '\n')>"; }
DATA="$(xcrun simctl get_app_container "$U" "$ID" data)/Library/Application Support"
mkdir -p "$DATA" && cp "$DEMO/library.json" "$DATA/library.json"
xcrun simctl status_bar "$U" override --time 9:41 --batteryState discharging --batteryLevel 92 --wifiBars 3 --cellularMode active --cellularBars 4
shot() { # name, seconds to wait, launch arguments
  local name=$1 wait=$2; shift 2
  xcrun simctl terminate "$U" "$ID" 2>/dev/null
  xcrun simctl launch "$U" "$ID" -demoDir "$DEMO" -lastPlayback "$(hex lastPlayback)" -recentPages "$(hex recentPages)" -hideTaste YES -mixGenres "Lo-fi|Synthwave|Indie folk|Deep focus" "$@" >/dev/null || echo "launch failed: $name"
  sleep "$wait"
  xcrun simctl io "$U" screenshot "$OUT/$name.png" >/dev/null 2>&1 || echo "no picture: $name"
}
shot home 15
shot now 9 -openScreen now
shot now-vinyl 9 -openScreen now -look vinyl
shot lyrics 9 -openScreen lyrics
shot lyrics-full 12 -openScreen lyricsFull
shot explore 12 -openScreen explore
shot mix 14 -openScreen mix
shot library 8 -openScreen library
shot analytics 8 -openScreen analytics
shot settings 8 -openScreen settings
exit 0
