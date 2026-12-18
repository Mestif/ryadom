#!/bin/zsh
# Records one promo scene (or all): [PROMO_LANG=en|es] promo/scripts/record.sh <scene|all> [light|evening]
#   scenes: today expense inbox reports reminder lists widgets theme
# light is the «Тёплая» theme; evening is «Вечер», switched on the way the app does it (the ryadom.theme setting,
# passed as a launch argument), with the simulator in dark appearance for the keyboard and system sheets.
# Output (format: /tmp/ryadom-promo/recordings/FORMAT.md): $RECORDINGS/<scene>-<theme>.mp4 and .json.
source "${0:A:h}/common.sh"

SCENES=(today expense inbox reports reminder lists widgets theme)
typeset -A TESTS=(today testToday expense testExpense inbox testInbox reports testReports reminder testReminder
                  lists testListsA widgets testWidgets theme testTheme)

scene="${1:-}"
theme="${2:-light}"
[[ "$theme" == dark ]] && theme=evening
[[ "$theme" == light || "$theme" == evening ]] || { echo "theme must be light or evening"; exit 64; }
if [[ "$scene" == "all" ]]; then
  for s in $SCENES; do
    [[ "$s" == theme && "$theme" == evening ]] && continue  # the switch is filmed from the light theme only
    "$0" "$s" "$theme"
  done
  exit 0
fi
[[ -n "${TESTS[$scene]:-}" ]] || { echo "usage: $0 <${(j:|:)SCENES}|all> [light|evening]"; exit 64; }
[[ -d "$APP" ]] || { echo "Run promo/scripts/setup-simulator.sh first"; exit 1; }

UDID="$(ensure_sim "$SIM_NAME")"
[[ "$theme" == evening ]] && { APP_THEME=evening; APPEARANCE=dark; } || { APP_THEME=original; APPEARANCE=light; }
xcrun simctl ui "$UDID" appearance "$APPEARANCE"

mkdir -p "$RECORDINGS"
WORK="$(mktemp -d /tmp/ryadom-rec-XXXX)"
container() { xcrun simctl get_app_container "$1" "$BUNDLE_ID" data; }

start_recording() { # udid file log
  xcrun simctl io "$1" recordVideo --codec h264 --force "$2" 2>"$3" &
  REC_PIDS+=($!)
  for _ in {1..100}; do grep -q "Recording started" "$3" 2>/dev/null && break; sleep 0.05; done
  /usr/bin/python3 -c 'import time; print(time.time())' > "$3.t0"
}

REC_PIDS=()
if [[ "$scene" == lists ]]; then
  # Two phones: B shows the same list and receives A's marks through the demo relay file.
  UDID_B="$(ensure_sim "$SIM_B_NAME")"
  xcrun simctl ui "$UDID_B" appearance "$APPEARANCE"
  xcrun simctl install "$UDID_B" "$APP"
  export PROMO_RELAY="$WORK/relay.txt"; : > "$PROMO_RELAY"
  xcrun simctl launch --terminate-running-process "$UDID_B" "$BUNDLE_ID" -ryadom-ui-testing -ryadom-demo -ryadom-demo-touches \
    -demoDate 2026-12-17 -ryadom.theme "$APP_THEME" -AppleLanguages "($PROMO_LANG)" -AppleLocale "$LOCALE" -ryadom-demo-tab lists \
    -ryadom-demo-relay "$PROMO_RELAY" -ryadom-demo-relay-role receive >/dev/null
  sleep 3
  start_recording "$UDID_B" "$WORK/raw-b.mov" "$WORK/rec-b.log"
fi
start_recording "$UDID" "$WORK/raw.mov" "$WORK/rec.log"
T0="$(cat "$WORK/rec.log.t0")"

set +e
run_test "$UDID" "${TESTS[$scene]}" "$APP_THEME" "$WORK/test.log"
TEST_STATUS=$?
set -e
sleep 0.5
for pid in $REC_PIDS; do kill -INT $pid; done
wait || true

if [[ $TEST_STATUS -ne 0 ]]; then
  grep -E "error|failed" "$WORK/test.log" | head -20
  echo "Scene $scene failed; raw files in $WORK"; exit 1
fi

cp "$(container "$UDID")/tmp/promo-touches.jsonl" "$WORK/touches.jsonl" 2>/dev/null || : > "$WORK/touches.jsonl"
NAME="$scene"; [[ "$scene" == lists ]] && NAME=lists-a
/usr/bin/python3 "${0:A:h}/cut.py" "$NAME" "$theme" "$WORK/raw.mov" "$WORK/test.log" "$WORK/touches.jsonl" "$T0" "" "" "$RECORDINGS"
if [[ "$scene" == lists ]]; then
  # Same wall-clock window as phone A, so both files share one timeline.
  read START END < <(/usr/bin/python3 -c '
import json, sys
ev = [json.loads(l.split("PROMO_EVENT ", 1)[1]) for l in open(sys.argv[1], errors="replace") if "PROMO_EVENT " in l]
print(next(e["t"] for e in ev if e["kind"] == "start"), next(e["t"] for e in ev if e["kind"] == "end"))' "$WORK/test.log")
  cp "$(container "$UDID_B")/tmp/promo-touches.jsonl" "$WORK/touches-b.jsonl" 2>/dev/null || : > "$WORK/touches-b.jsonl"
  /usr/bin/python3 "${0:A:h}/cut.py" lists-b "$theme" "$WORK/raw-b.mov" /dev/null "$WORK/touches-b.jsonl" "$(cat "$WORK/rec-b.log.t0")" "$START" "$END" "$RECORDINGS"
  xcrun simctl terminate "$UDID_B" "$BUNDLE_ID" || true
fi
echo "Recorded $RECORDINGS/$NAME-$theme.mp4"
[[ -n "${KEEP:-}" ]] && echo "Raw files kept in $WORK" || rm -rf "$WORK"
