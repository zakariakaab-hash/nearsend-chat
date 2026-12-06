#!/bin/zsh
# Captures the raw app screens for the store pictures, in the given languages, on one simulator.
# Usage: capture.sh iphone|ipad <app path> [lang ...]   (no languages: all 12)
# ONLY=07_privacy capture.sh ...   retakes just the named shots (space separated).
# Writes raw-i18n/<kind>/<lang>/<name>.png. The app's demo data (-storeScreenshots YES) fills every screen.
KIND=$1; APP=$2; shift 2
LANGS=($@); (( $#LANGS )) || LANGS=(en sv es fr de pt it ar tr ru zh-Hans ja)
[[ $KIND == iphone ]] && D=155AB253-8B8E-4FCC-9FF6-4C7B1084ED50 || D=4855A512-537D-4956-B90D-331F7B9012A7
HERE=${0:A:h}
xcrun simctl boot $D 2>/dev/null; xcrun simctl bootstatus $D >/dev/null
xcrun simctl ui $D appearance light
xcrun simctl status_bar $D override --time "9:41" --cellularMode notSupported --wifiMode failed --wifiBars 0 --batteryState discharging --batteryLevel 100
xcrun simctl privacy $D grant location app.nearsend.chat 2>/dev/null
# Order matters: the screens with demo photos and voice messages come last, as those stay in the chat list afterwards.
SPECS=(
  "01_nearby:-tab 0 -demoMedia none"
  "03_chats:-tab 1 -demoMedia none"
  "04_sos:-tab 3"
  "06_announcements:-tab 0 -scrollAnnouncements YES"
  "07_privacy:-tab 2 -openPage privacy -hideMe <true/>"
  "04_group:-tab 1 -openThread YES -threadID g:demo"
  "02_chat_voice:-tab 1 -openThread YES -threadID a -demoMedia voice"
  "05_photo:-tab 1 -openThread YES -threadID a -demoMedia photo"
  "05_media:-tab 1 -openThread YES -threadID a -demoMedia both"
)
for L in $LANGS; do
  OUT=$HERE/raw-i18n/$KIND/$L; mkdir -p $OUT
  # A fresh install for each language, so no chat state carries over; one warm-up launch, as the first is slow.
  xcrun simctl uninstall $D app.nearsend.chat 2>/dev/null; xcrun simctl install $D "$APP"
  xcrun simctl privacy $D grant location app.nearsend.chat 2>/dev/null
  xcrun simctl launch $D app.nearsend.chat -onboarded YES -storeScreenshots YES -nickname Alex -language $L >/dev/null; sleep 15
  # The demo photo lives in the app's own folder, which the reinstall emptied.
  PH="$(xcrun simctl get_app_container $D app.nearsend.chat data)/Library/Application Support/photos"
  mkdir -p "$PH"; cp $HERE/demo-photo.jpg "$PH/demo-photo.img"
  for spec in $SPECS; do
    n=${spec%%:*}; a=${spec#*:}
    [[ -n $ONLY && " $ONLY " != *" $n "* ]] && continue
    # Checked by capture_check.py (blank, or Privacy not open or scrolled): up to 4 tries, waiting longer each time.
    for t in 1 2 3 4; do
      xcrun simctl terminate $D app.nearsend.chat 2>/dev/null
      xcrun simctl launch $D app.nearsend.chat -onboarded YES -storeScreenshots YES -nickname Alex -language $L ${=a} >/dev/null
      sleep $(( 4 + 5 * t )); [[ $n == 07_privacy ]] && sleep 8
      xcrun simctl io $D screenshot $OUT/$n.png >/dev/null 2>&1
      python3 $HERE/capture_check.py $OUT/$n.png $n $KIND && break
      echo "$KIND $L $n: retry $t"
    done
  done
  echo "$KIND $L done"
done
