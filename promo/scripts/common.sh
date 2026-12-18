#!/bin/zsh
# Shared settings for the promo recording scripts.
set -euo pipefail
PROMO_DIR="${0:A:h:h}"
REPO_DIR="${PROMO_DIR:h}"
# PROMO_LANG=ru|en|es: the language of the app and the keyboard. English and Spanish use their own copies of the
# Russian simulators (cloned with the widgets already on the home screen) and their own recordings folder.
PROMO_LANG="${PROMO_LANG:-ru}"
[[ "$PROMO_LANG" == (ru|en|es) ]] || { echo "PROMO_LANG must be ru, en or es"; exit 64; }
typeset -A LOCALES=(ru ru_BY en en_US es es_ES)
typeset -A KEYBOARDS=(ru "ru_RU@sw=Russian;hw=Automatic" en "en_US@sw=QWERTY;hw=Automatic" es "es_ES@sw=QWERTY-Spanish;hw=Automatic")
LOCALE="${LOCALES[$PROMO_LANG]}"
SUFFIX=""; [[ "$PROMO_LANG" == ru ]] || SUFFIX=" ${PROMO_LANG:u}"
SIM_NAME="iPhone 18 Pro Promo$SUFFIX"
SIM_B_NAME="iPhone 18 Pro Promo B$SUFFIX"
SIM_TYPE="com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro"
DERIVED="${PROMO_DERIVED_DATA:-/tmp/ryadom-promo-pp-dd}"
RECORDINGS="${PROMO_RECORDINGS:-/tmp/ryadom-promo/recordings}"
[[ "$PROMO_LANG" == ru ]] || RECORDINGS="$RECORDINGS/$PROMO_LANG"
BUNDLE_ID="com.mestif.ryadom"
APP="$DERIVED/Build/Products/Debug-iphonesimulator/Ryadom.app"

sim_udid() {
  xcrun simctl list devices -j | /usr/bin/python3 -c '
import json, sys
name = sys.argv[1]
for runtime, devices in json.load(sys.stdin)["devices"].items():
    for d in devices:
        if d["name"] == name and d.get("isAvailable", True):
            print(d["udid"]); sys.exit()' "$1"
}

status_bar() {
  xcrun simctl status_bar "$1" override --time "9:41" --batteryState discharging --batteryLevel 100 \
    --cellularMode active --cellularBars 4 --wifiMode active --wifiBars 3 --dataNetwork wifi
}

boot() {
  xcrun simctl boot "$1" 2>/dev/null || true
  xcrun simctl bootstatus "$1" -b >/dev/null
}

# Sets the language, region and keyboard of a shut-down simulator.
set_language() {
  xcrun simctl boot "$1" 2>/dev/null || true
  xcrun simctl bootstatus "$1" -b >/dev/null
  xcrun simctl spawn "$1" defaults write "Apple Global Domain" AppleLanguages -array "$PROMO_LANG"
  xcrun simctl spawn "$1" defaults write "Apple Global Domain" AppleLocale -string "$LOCALE"
  xcrun simctl spawn "$1" defaults write "Apple Global Domain" AppleKeyboards -array "${KEYBOARDS[$PROMO_LANG]}" "emoji@sw=Emoji"
  xcrun simctl spawn "$1" defaults write com.apple.Preferences KeyboardsCurrentAndNext -array "${KEYBOARDS[$PROMO_LANG]}" "emoji@sw=Emoji"
  xcrun simctl shutdown "$1"
}

# Creates the simulator once: Russian, region ru_BY, 24-hour time without a leading zero (status bar «9:41»).
# English and Spanish copies are clones of the Russian one with another language, region and keyboard.
ensure_sim() {
  local name="$1" udid
  udid="$(sim_udid "$name")"
  if [[ -z "$udid" && "$PROMO_LANG" != ru ]]; then
    local base="${name% ${PROMO_LANG:u}}" base_udid
    base_udid="$(sim_udid "$base")"
    [[ -n "$base_udid" ]] || { echo "Run PROMO_LANG=ru promo/scripts/setup-simulator.sh first" >&2; exit 1; }
    xcrun simctl shutdown "$base_udid" 2>/dev/null || true
    udid="$(xcrun simctl clone "$base_udid" "$name")"
    set_language "$udid"
  fi
  if [[ -z "$udid" ]]; then
    local runtime
    runtime="$(xcrun simctl list runtimes -j | /usr/bin/python3 -c 'import json,sys; print([r["identifier"] for r in json.load(sys.stdin)["runtimes"] if r["platform"]=="iOS" and r["isAvailable"]][-1])')"
    udid="$(xcrun simctl create "$name" "$SIM_TYPE" "$runtime")"
    boot "$udid"
    xcrun simctl spawn "$udid" defaults write "Apple Global Domain" AppleLanguages -array ru-RU
    xcrun simctl spawn "$udid" defaults write "Apple Global Domain" AppleLocale -string ru_BY
    xcrun simctl spawn "$udid" defaults write "Apple Global Domain" AppleICUTimeFormatStrings \
      -dict 1 "H:mm" 2 "H:mm:ss" 3 "H:mm:ss z" 4 "H:mm:ss zzzz"
    xcrun simctl shutdown "$udid"
  fi
  boot "$udid"
  status_bar "$udid"
  echo "$udid"
}

run_test() { # udid test-name theme logfile
  TEST_RUNNER_PROMO_RECORD=1 TEST_RUNNER_PROMO_THEME="$3" TEST_RUNNER_PROMO_LANG="$PROMO_LANG" TEST_RUNNER_PROMO_RELAY="${PROMO_RELAY:-/tmp/ryadom-promo-relay}" \
    xcodebuild -project "$REPO_DIR/Ryadom.xcodeproj" -scheme Ryadom -destination "id=$1" \
    -derivedDataPath "$DERIVED" test-without-building -only-testing:"RyadomUITests/PromoScenes/$2" >"$4" 2>&1
}
