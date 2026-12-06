#!/bin/zsh
# Record one App Preview clip from the iPhone simulator.
# Usage: record.sh <out.mov> <seconds> <launch args...>
# Starts the app with the given demo arguments, waits for it to settle, then records for <seconds>.
# With seconds = 0 it records until the file <out.mov>.stop appears (for clips with taps and typing).
DEV=155AB253-8B8E-4FCC-9FF6-4C7B1084ED50
OUT=$1; SECS=$2; shift 2
BASE=(-onboarded YES -nickname Alex -storeScreenshots YES -language en)
xcrun simctl terminate $DEV app.nearsend.chat 2>/dev/null
xcrun simctl launch $DEV app.nearsend.chat "${BASE[@]}" "$@" >/dev/null
sleep 7
rm -f "$OUT" "$OUT.stop"
xcrun simctl io $DEV recordVideo --codec=h264 --force "$OUT" 2>/dev/null &
REC=$!
sleep 1
if [[ $SECS == 0 ]]; then
  while [[ ! -e "$OUT.stop" ]]; do sleep 0.3; done
else
  sleep $SECS
fi
kill -INT $REC; wait $REC
echo recorded "$OUT"
