#!/bin/zsh
# [PROMO_LANG=en|es] Creates (once) the simulators «iPhone 18 Pro Promo» and «iPhone 18 Pro Promo B» (the second phone of the lists
# scene), builds the app and the UI tests, and runs the prepare scene that grants notifications and warms up the
# first launch, and puts the widgets on the home screen. Other simulators are never touched.
source "${0:A:h}/common.sh"
UDID="$(ensure_sim "$SIM_NAME")"
UDID_B="$(ensure_sim "$SIM_B_NAME")"
cd "$REPO_DIR"
xcodebuild -project Ryadom.xcodeproj -scheme Ryadom -destination "id=$UDID" -derivedDataPath "$DERIVED" build-for-testing -quiet
xcrun simctl install "$UDID_B" "$APP"
for theme in original evening; do
  run_test "$UDID" testPrepare "$theme" /tmp/ryadom-promo-prepare.log || { tail -20 /tmp/ryadom-promo-prepare.log; exit 1; }
done
# Scene 7: the three widgets on the home screen (once; a second run would add them again). The English and
# Spanish simulators are clones of the Russian one and already have them.
if [[ "$PROMO_LANG" == ru && ! -f "$RECORDINGS/.widgets-$UDID" ]]; then
  run_test "$UDID" testPrepareWidgets original /tmp/ryadom-promo-prepare.log || { tail -20 /tmp/ryadom-promo-prepare.log; exit 1; }
  # Then the widgets get a page of their own (SpringBoard reads its layout on boot), without the test runner's icon.
  xcrun simctl shutdown "$UDID"
  /usr/bin/python3 "${0:A:h}/widgets-page.py" "$HOME/Library/Developer/CoreSimulator/Devices/$UDID/data/Library/SpringBoard/IconState.plist"
  boot "$UDID"; status_bar "$UDID"
  mkdir -p "$RECORDINGS" && touch "$RECORDINGS/.widgets-$UDID"
fi
echo "Ready: $SIM_NAME ($UDID), $SIM_B_NAME ($UDID_B)"
