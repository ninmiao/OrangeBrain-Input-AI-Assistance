#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Simulator end-to-end run of the real keyboard extension (docs/IOS_PLAN.md sections 6.2, 8).
#
#   phase A  keyboard enabled, no Full Access: typing through the system keyboard (nihao + candidate,
#            a sentence + space, backspace while composing, 中/EN), memory measured from outside
#   settings Settings UI: Allow Full Access
#   phase B  Full Access: the keyboard learns a phrase, the app deploys while the keyboard runs, the
#            keyboard process is killed, a new one must still offer the learned phrase first
#   ai       (E2E_MODE=ai) the AI row against a mock service on 127.0.0.1: a typo is corrected and adopted,
#            the emoji key takes over a running assistant request, nothing is sent from a password field or
#            without Full Access; the log of the mock service is checked
#
# The XCUITest cannot reach into the simulator, so it asks this script (files named request-<name>
# in its result folder, answered with done-<name>) to measure `footprint`, run the app deployment
# and kill the keyboard process. Every check is written to e2e.md; the exit code is the gate.
#
# env: SIM_UDID  PRODUCTS_DIR  DERIVED_DATA  CI_OUT  [PROJECT]  [CONFIGURATION=Release]
#      [E2E_MODE=full|typing|hosts|ai]  [FOOTPRINT_BUDGET_MB=55]
set -uo pipefail

UDID="${SIM_UDID:?SIM_UDID}"
OUT="${CI_OUT:?CI_OUT}"
PRODUCTS="${PRODUCTS_DIR:?PRODUCTS_DIR}"
export DERIVED_DATA="${DERIVED_DATA:?DERIVED_DATA}"
export PROJECT="${PROJECT:-ios/OrangeCell.xcodeproj}"
export CONFIGURATION="${CONFIGURATION:-Release}"
MODE="${E2E_MODE:-full}"
BUDGET="${FOOTPRINT_BUDGET_MB:-55}"
SCRIPTS="$(cd "$(dirname "$0")" && pwd)"
SHOTS="$OUT/screenshots"
LOGS="$OUT/logs"
mkdir -p "$SHOTS" "$LOGS" "${RUNNER_TEMP:-/tmp}/results"
export CI_OUT="$OUT"

APP_ID=io.github.ninmiao.orangecell
KB_ID=io.github.ninmiao.orangecell.keyboard
SIM_DATA="$HOME/Library/Developer/CoreSimulator/Devices/$UDID/data"
RESULT="$OUT/e2e.md"
FOOTPRINTS="$OUT/footprints.tsv"
: > "$RESULT"
: > "$FOOTPRINTS"
FAILURES=0

log() { echo "[e2e] +${SECONDS}s $*"; }
row() { echo "| $1 | $2 |" >> "$RESULT"; log "$1: $2"; }
check() {
  # check <name> <0|1 as exit status of the condition> [detail]
  if [ "$2" -eq 0 ]; then row "$1" "PASS ${3:-}"; else row "$1" "**FAIL** ${3:-}"; FAILURES=$((FAILURES + 1)); fi
}

shrink() {
  local size
  size=$(wc -c < "$1" 2>/dev/null | tr -d ' ' || echo 0)
  if [ "${size:-0}" -gt 300000 ]; then sips -Z 1200 "$1" >/dev/null 2>&1 || true; fi
}

shot() {
  local file="$SHOTS/$1.png"
  if xcrun simctl io "$UDID" screenshot --type=png "$file" >/dev/null 2>&1; then shrink "$file"; else log "screenshot $1 failed"; fi
}

boot() {
  xcrun simctl boot "$UDID" >/dev/null 2>&1 || true
  xcrun simctl bootstatus "$UDID" -b >/dev/null 2>&1 || true
}

reboot() {
  xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true
  boot
}

# Push, widgets, photos, health, Siri and the like: nothing a keyboard needs. In a new simulator they keep the three
# cores of a runner busy for minutes, and the first UI test after a start then ran into time-outs.
UNUSED_SERVICES="
apsd amsaccountsd amsengagementd ap.adprivacyd ap.promotedcontentd activityawardsd activitysharingd appstored askpermissiond
assetsd photoanalysisd photolibraryd mediaanalysisd medialibraryd assistant_cdmd assistant_service assistantd siri.context.service
siriactionsd siriinferenced siriknowledged sirittsd avatarsd BiomeAgent biomesyncd calaccessd carkitd chronod cloudd
contacts.postersyncd corespotlightservice searchd spotlightknowledged spotlightknowledged.updater dataaccess.dataaccessd
duetexpertd proactived proactiveeventtrackerd suggestd email.maild icloudmailagent familycircled feedbackd financed
findmy.findmylocated fitcore fitnesscoachingd fitnessintelligenced followupd gamed generativeexperiencesd geoanalyticsd geod navd
healthappd healthcontentd healthd homed homeeventsd identityservicesd intelligencecontextd intelligenceplatformd
knowledgeconstructiond itunescloudd itunesstored jetpackassetd modelcatalogd modelmanagerd nanoprefsyncd.2 nanoregistryd
nanoregistrylaunchd nanotimekitcompaniond newsd parsecd parsec-fbf passd peopled remindd replicatord routined
SafariBookmarksSyncAgent WebBookmarks.webbookmarksd sleepd sociallayerd sportsd StatusKitAgent triald tvremoted
UsageTrackingAgent voicebankingd wcd weatherd
"

running_unused_services() {
  xcrun simctl spawn "$UDID" launchctl list 2>/dev/null \
    | awk -v names="$(echo $UNUSED_SERVICES)" 'BEGIN {count = split(names, list, " "); for (i = 1; i <= count; i++) unused["com.apple." list[i]] = 1}
        $1 > 0 && $3 in unused {print $3}'
}

stop_unused_services() {
  local label
  if [ -n "${GITHUB_ACTIONS:-}" ]; then sudo -n mdutil -a -i off >/dev/null 2>&1 & fi
  log "$(running_unused_services | wc -l | tr -d ' ') unused services running"
  for label in $UNUSED_SERVICES; do echo "$label"; done \
    | xargs -P 6 -I{} xcrun simctl spawn "$UDID" launchctl bootout "system/com.apple.{}" >> "$LOGS/services.txt" 2>&1 || true
  log "$(running_unused_services | wc -l | tr -d ' ') unused services left"
}

# wait_until_idle <seconds>: until two samples in a row leave 40 percent of the processor free.
wait_until_idle() {
  local limit=$((SECONDS + $1)) idle calm=0
  while [ "$SECONDS" -lt "$limit" ]; do
    idle="$(top -l 2 -s 2 -n 0 2>/dev/null | awk '/CPU usage/ {value = $(NF - 1)} END {print int(value)}')"
    if [ "${idle:-0}" -ge 40 ]; then calm=$((calm + 1)); else calm=0; fi
    if [ "$calm" -ge 2 ]; then log "idle"; return; fi
  done
  log "still busy after $1 s"
}

keyboard_pid() { pgrep -f "OrangeCellKeyboard.appex/OrangeCellKeyboard" | head -n 1; }

newest() {
  # newest file with this name anywhere in the simulator containers
  find "$SIM_DATA/Containers" -name "$1" -print0 2>/dev/null | xargs -0 ls -t 2>/dev/null | head -n 1
}

group_directory() {
  local meta
  meta="$(find "$SIM_DATA/Containers/Shared/AppGroup" -maxdepth 2 -name '.com.apple.mobile_container_manager.metadata.plist' -print0 2>/dev/null \
    | xargs -0 grep -l 'group.io.github.ninmiao.orangecell' 2>/dev/null | head -n 1)"
  if [ -n "$meta" ]; then dirname "$meta"; fi
}

footprint_mb() {
  python3 - "$1" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf8", errors="replace").read()
m = re.search(r"Footprint:\s*([\d.]+)\s*(KB|MB|GB)", text)
if not m:
    print("n/a")
else:
    value = float(m.group(1)); unit = m.group(2)
    print(round(value / 1024 if unit == "KB" else value * 1024 if unit == "GB" else value, 1))
PY
}

# ------------------------------------------------------------------ helper requests of the UI test

measure_footprint() {
  local label="$1" pid mb
  pid="$(keyboard_pid || true)"
  if [ -z "$pid" ]; then
    row "footprint $label" "keyboard process not running"
    printf '%s\tn/a\n' "$label" >> "$FOOTPRINTS"
    return
  fi
  footprint "$pid" > "$LOGS/footprint-$label.txt" 2>&1 || true
  # Where the memory goes is recorded once per run: vmmap holds the keyboard still for many seconds.
  case "$label" in
    typing | ai) vmmap -summary "$pid" > "$LOGS/vmmap-$label.txt" 2>&1 || true ;;
  esac
  mb="$(footprint_mb "$LOGS/footprint-$label.txt")"
  printf '%s\t%s\n' "$label" "$mb" >> "$FOOTPRINTS"
  row "keyboard process footprint after $label ($CONFIGURATION, pid $pid)" "$mb MB"
  # The keyboard report of this very process (it is rewritten 1.5 s after the last key).
  sleep 3
  local report unhandled c
  report="$(newest report-keyboard.json || true)"
  if [ -n "$report" ]; then
    cp "$report" "$LOGS/report-keyboard-at-$label.json"
    unhandled="$(json_field "$report" unhandledLetters)"
    c=1; [ "$unhandled" = "0" ] && c=0
    check "no letter fell through to plain text in 中 mode (until $label)" "$c" "(unhandledLetters=${unhandled:-n/a})"
  fi
}

read_stamp() {
  local group
  group="$(group_directory)"
  if [ -n "$group" ] && [ -f "$group/state/deploy-stamp" ]; then cat "$group/state/deploy-stamp"; fi
}

deploy_from_app() {
  local marker="$OUT/.deploy-marker" before after result waited=0 ok changed
  before="$(read_stamp)"
  touch "$marker"
  sleep 1
  xcrun simctl launch "$UDID" "$APP_ID" -OCDeploy >/dev/null 2>&1
  result=""
  while [ "$waited" -lt 90 ]; do
    result="$(find "$SIM_DATA/Containers" -name deploy-result.json -newer "$marker" 2>/dev/null | head -n 1)"
    [ -n "$result" ] && break
    sleep 1
    waited=$((waited + 1))
  done
  xcrun simctl terminate "$UDID" "$APP_ID" >/dev/null 2>&1 || true
  after="$(read_stamp)"
  if [ -n "$result" ]; then cp "$result" "$LOGS/deploy-result.json"; fi
  ok=1
  if [ -n "$result" ] && grep -q '"success" *: *true' "$result"; then ok=0; fi
  check "app deployment while the keyboard runs" "$ok" "(${waited}s)"
  changed=1
  if [ -n "$after" ] && [ "$after" != "$before" ]; then changed=0; fi
  check "deploy stamp changed" "$changed" "(before: ${before:-none}, after: ${after:-none})"
}

kill_keyboard() {
  local pid
  pid="$(keyboard_pid || true)"
  if [ -z "$pid" ]; then row "kill keyboard process" "not running"; return; fi
  kill -9 "$pid" 2>/dev/null || true
  sleep 2
  row "kill keyboard process" "killed pid $pid"
}

serve_requests() {
  local dir="$1" request name
  for request in "$dir"/request-*; do
    [ -e "$request" ] || continue
    name="${request##*/request-}"
    [ -e "$dir/done-$name" ] && continue
    log "request: $name"
    case "$name" in
      footprint-*) measure_footprint "${name#footprint-}" ;;
      deploy) deploy_from_app ;;
      kill-keyboard) kill_keyboard ;;
      *) row "unknown request" "$name" ;;
    esac
    : > "$dir/done-$name"
  done
}

# run_ui_test_once <tag> <OrangeCellUITests/Class[/method]>; returns the exit code of the tests
run_ui_test_once() {
  local tag="$1" target="$2" pid code
  bash "$SCRIPTS/ui-test.sh" "$tag" "$target" &
  pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    serve_requests "$OUT/ui-$tag"
    sleep 1
  done
  wait "$pid"
  code=$?
  return "$code"
}

# simulator_stalled <tag>: every error of the run says that the simulator did not answer (an app that never came
# up, an accessibility call without a reply). A failed assertion never counts.
simulator_stalled() {
  local errors
  errors="$(grep -E ': error: -\[' "$LOGS/ui-$1.log" 2>/dev/null || true)"
  [ -n "$errors" ] && ! grep -qvE 'Timed out attempting to launch app|Timed out while requesting launch progress|kAXErrorIPCTimeout' <<< "$errors"
}

# run_ui_test <tag> <test> [again|fresh|never]: one more run after a stalled simulator, and only then.
#   again  the test can be repeated as it is
#   fresh  it teaches the keyboard a phrase: forget what the first run may have learned
#   never  it needs what an earlier test left behind, and changes it
run_ui_test() {
  local tag="$1" target="$2" retry="${3:-again}" code
  run_ui_test_once "$tag" "$target"
  code=$?
  if [ "$code" -eq 0 ] || [ "$retry" = never ] || ! simulator_stalled "$tag"; then return "$code"; fi
  cp "$LOGS/ui-$tag.tail.txt" "$LOGS/ui-$tag-first-run.tail.txt" 2>/dev/null || true
  cp "$LOGS/ui-$tag.errors.txt" "$LOGS/ui-$tag-first-run.errors.txt" 2>/dev/null || true
  row "$tag" "the simulator stopped answering: restarted, second and last run (see ui-$tag-first-run logs)"
  xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true
  if [ "$retry" = fresh ]; then
    find "$SIM_DATA/Containers/Data/PluginKitPlugin" -type d -name rime-user -prune -exec rm -rf {} + 2>/dev/null || true
  fi
  boot
  stop_unused_services
  wait_until_idle 120
  run_ui_test_once "$tag" "$target"
}

collect_reports() {
  # collect_reports <tag>: the keyboard and app reports as they are now
  local keyboard app
  keyboard="$(newest report-keyboard.json || true)"
  app="$(newest report-app.json || true)"
  if [ -n "$keyboard" ]; then cp "$keyboard" "$LOGS/report-keyboard-$1.json"; fi
  if [ -n "$app" ]; then cp "$app" "$LOGS/report-app-$1.json"; fi
}

json_field() {
  # json_field <file> <key>  -> value or empty
  python3 - "$1" "$2" <<'PY'
import json, sys
try:
    value = json.load(open(sys.argv[1], encoding="utf8")).get(sys.argv[2])
except Exception:
    value = None
if value is None:
    print("")
elif isinstance(value, bool):
    print("true" if value else "false")
else:
    print(value)
PY
}

list_userdb() {
  # list_userdb <tag>: where the user dictionary files ended up
  {
    echo "== App Group rime-user"
    local group
    group="$(group_directory)"
    if [ -n "$group" ]; then ls -lR "$group/rime-user" 2>/dev/null | head -n 80; fi
    echo "== keyboard private Application Support rime-user"
    find "$SIM_DATA/Containers/Data/PluginKitPlugin" -type d -name rime-user 2>/dev/null | while read -r dir; do
      echo "$dir"
      ls -lR "$dir" 2>/dev/null | head -n 80
    done
  } > "$LOGS/userdb-$1.txt" 2>&1
}

# ---------------------------------------------------------------------------------- start

{
  echo "### Simulator end-to-end ($CONFIGURATION, $MODE)"
  echo
  echo "| step | result |"
  echo "| --- | --- |"
} >> "$RESULT"

if [ ! -d "$PRODUCTS/OrangeCell.app" ] || [ ! -d "$PRODUCTS/OCTestHost.app" ]; then
  row "products" "missing OrangeCell.app or OCTestHost.app in $PRODUCTS"
  exit 2
fi

boot
log "booted"
stop_unused_services
[ "$MODE" = smoke ] || shot "e2e-00-springboard"
if ! xcrun simctl install "$UDID" "$PRODUCTS/OrangeCell.app"; then row "install OrangeCell.app" "FAILED"; exit 2; fi
if ! xcrun simctl install "$UDID" "$PRODUCTS/OCTestHost.app"; then row "install OCTestHost.app" "FAILED"; exit 2; fi
if [ "$MODE" != smoke ] && [ -d "$PRODUCTS/OCTestHost2.app" ]; then xcrun simctl install "$UDID" "$PRODUCTS/OCTestHost2.app" || row "install OCTestHost2.app" "FAILED"; fi
row "install" "ok (app with keyboard extension, test host)"

# The app leaves its probe file and key sample in the App Group when asked to.
if [ "$MODE" != smoke ]; then
  xcrun simctl launch "$UDID" "$APP_ID" -OCRunSelfTest >/dev/null 2>&1
  sleep 6
  xcrun simctl terminate "$UDID" "$APP_ID" >/dev/null 2>&1 || true
fi

# Make the system offer our keyboard (docs/IOS_PLAN.md section 8, method 1): the entry is the
# extension's bundle id. Two more keyboards are listed, so the system asks for a globe key.
seed_keyboards() {
  xcrun simctl spawn "$UDID" defaults write -g AppleKeyboards -array "$KB_ID" "en_US@sw=QWERTY;hw=Automatic" "emoji@sw=Emoji" >> "$LOGS/seed.txt" 2>&1
  xcrun simctl spawn "$UDID" defaults write -g AppleKeyboardsExpanded -int 1 >> "$LOGS/seed.txt" 2>&1
  # When the system brings up its own keyboard first, its introduction to slide typing covers the globe key.
  xcrun simctl spawn "$UDID" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true >> "$LOGS/seed.txt" 2>&1
}
# An app reads the list when it starts: start the hosts and the keyboard anew, not the whole simulator.
apply_keyboards() {
  local id
  for id in testhost testhost2; do xcrun simctl terminate "$UDID" "$APP_ID.$id" >/dev/null 2>&1 || true; done
  pkill -9 -f "OrangeCellKeyboard.appex/OrangeCellKeyboard" >/dev/null 2>&1 || true
}
: > "$LOGS/seed.txt"
seed_keyboards
apply_keyboards
wait_until_idle 120

if [ "$MODE" = smoke ]; then
  exec bash "$SCRIPTS/ui-test.sh" smoke \
    OrangeCellUITests/KeyboardUITests/testInstalledKeyboardCommitsFirstCandidate \
    OrangeCellUITests/EmbeddedKeyboardUITests/testReturnHoldDeletesAndReleaseDoesNotInsertNewline \
    OrangeCellUITests/EmbeddedKeyboardUITests/testLetterGapRoutesToTheNearestKey     OrangeCellUITests/EmbeddedKeyboardUITests/testFunctionPageAndReadmeShots
fi

# ------------------------------------------------------------ hosts mode: two host apps, kills
if [ "$MODE" = "hosts" ]; then
  userdb_intact() {
    # userdb_intact <tag>: the shared user dictionary folder of the keyboard is whole
    local dir old files
    dir="$(find "$SIM_DATA/Containers/Data/PluginKitPlugin" -type d -name rime-user 2>/dev/null | head -n 1)"
    list_userdb "$1"
    c=1
    if [ -n "$dir" ] && ls "$dir"/*.userdb/CURRENT >/dev/null 2>&1; then c=0; fi
    check "$1: the user dictionary folder exists with a CURRENT file" "$c" "(${dir:-none})"
    old="$(find "$SIM_DATA/Containers/Data/PluginKitPlugin" -name '*.userdb.old' 2>/dev/null | wc -l | tr -d ' ')"
    c=1; [ "$old" = "0" ] && c=0
    check "$1: no *.userdb.old (librime did not repair or rename the dictionary)" "$c" "($old found)"
    files="$(find "$SIM_DATA/Containers/Data/PluginKitPlugin" -type d -name '*.userdb' 2>/dev/null | wc -l | tr -d ' ')"
    row "$1: user dictionary folders" "$files"
  }
  if run_ui_test "hosts" "OrangeCellUITests/KeyboardUITests/testLearningAcrossTwoHostApps" fresh; then
    check "two host apps take turns typing and learning (one dictionary, both phrases)" 0
  else
    check "two host apps take turns typing and learning (one dictionary, both phrases)" 1 "(see ui-hosts logs and screenshots)"
  fi
  collect_reports "H"
  userdb_intact "after the two hosts"
  if [ -f "$LOGS/report-keyboard-H.json" ]; then
    mode="$(json_field "$LOGS/report-keyboard-H.json" userDictionaryMode)"
    unhandled="$(json_field "$LOGS/report-keyboard-H.json" unhandledLetters)"
    row "keyboard report (two hosts)" "userDictionaryMode=$mode unhandledLetters=$unhandled engineReadyMs=$(json_field "$LOGS/report-keyboard-H.json" engineReadyMs) firstCandidatesMs=$(json_field "$LOGS/report-keyboard-H.json" firstCandidatesMs)"
    c=1; [ "$unhandled" = "0" ] && c=0
    check "two hosts: no letter fell through to plain text" "$c" "(unhandledLetters=$unhandled)"
  fi
  if run_ui_test "kill" "OrangeCellUITests/KeyboardUITests/testLearningSurvivesAKillRightAfterTheCommit" never; then
    check "kill -9 right after a commit (no hide, no deployment): the last word and the earlier one are both learned" 0
  else
    check "kill -9 right after a commit (no hide, no deployment): the last word and the earlier one are both learned" 1 "(see ui-kill logs and screenshots)"
  fi
  collect_reports "K"
  userdb_intact "after the kill"
fi

# ------------------------------------------------------- ai mode: the AI row against a mock service
if [ "$MODE" = "ai" ]; then
  MOCK_PORT=18765
  MOCK_LOG="$LOGS/mock-ai.jsonl"
  MOCK_READY="$OUT/.mock-ready"
  rm -f "$MOCK_READY"
  python3 "$SCRIPTS/mock_ai_server.py" --port "$MOCK_PORT" --log "$MOCK_LOG" --ready-file "$MOCK_READY" > "$LOGS/mock-ai.out" 2>&1 &
  MOCK_PID=$!
  for _ in $(seq 1 40); do [ -f "$MOCK_READY" ] && break; sleep 0.25; done
  c=1; [ -f "$MOCK_READY" ] && c=0
  check "ai: the mock service listens on 127.0.0.1:$MOCK_PORT (no real network, no real key)" "$c"

  mock_requests() { grep -c '"event": "request"' "$MOCK_LOG" 2>/dev/null || true; }

  check_mock() {
    # check_mock <tag>: what the mock service saw so far
    python3 - "$MOCK_LOG" "$1" > "$LOGS/mock-checks-$1.txt" <<'PY'
import json, sys
events = [json.loads(line) for line in open(sys.argv[1], encoding="utf8") if line.strip()]
requests = [e for e in events if e["event"] == "request"]
ends = {e["id"]: e for e in events if e["event"] in ("complete", "aborted")}
tag = sys.argv[2]


def verdict(ok, name):
    print(("PASS" if ok else "FAIL") + "\t" + name)


verdict(all(r["authorized"] for r in requests), "every request carried the stored key in its header")
verdict(not any(r["bodyHasKey"] for r in requests), "the key is never inside a request body")
verdict(not any(e["event"] == "bad-request" for e in events), "the shared core built bodies the service could read")
if tag == "ai":
    auto = [r for r in requests if r["kind"] == "assistant" and r["input"] == "woyaochihuogou"]
    verdict(bool(auto), "typing the pinyin of a typo sent an automatic request (correction + assistant) with that pinyin")
    manual = [r for r in requests if r["kind"] == "assistant" and r["input"] == "我要吃火锅"]
    emoji = [r for r in requests if r["kind"] == "emoji"]
    verdict(bool(manual) and bool(emoji) and emoji[-1]["id"] > manual[-1]["id"],
            "the assistant key and then the emoji key each sent a request, the emoji one last")
    ended = ends.get(manual[-1]["id"], {}) if manual else {}
    verdict(ended.get("event") == "aborted",
            "the assistant request was dropped by the keyboard when the emoji key took over (the service saw the connection close)")
    verdict(any(e["event"] == "aborted" for e in events if e.get("kind") == "assistant"), "at least one running request was cancelled by a newer one")
if tag == "secure":
    verdict(not any("secretpass" in r["input"] for r in requests), "nothing typed in the password field was sent")
PY
    while IFS=$'\t' read -r verdict name; do
      c=1; [ "$verdict" = "PASS" ] && c=0
      check "ai ($1): $name" "$c"
    done < "$LOGS/mock-checks-$1.txt"
  }

  # Full Access: the keyboard needs it for the configuration, the key and the network.
  if OC_FULL_ACCESS=on run_ui_test "settings-fullaccess" "OrangeCellUITests/EnableKeyboardUITests"; then
    check "Settings UI: Allow Full Access" 0
  else
    check "Settings UI: Allow Full Access" 1 "(see ui-settings-fullaccess logs)"
  fi
  seed_keyboards
  apply_keyboards

  # The app agrees to cloud AI, stores a made-up key and routes the three endpoints to the mock service.
  xcrun simctl launch "$UDID" "$APP_ID" -OCSeedAi "http://127.0.0.1:$MOCK_PORT" -OCSeedAiMode assistant >/dev/null 2>&1
  sleep 6
  xcrun simctl terminate "$UDID" "$APP_ID" >/dev/null 2>&1 || true
  group="$(group_directory)"
  c=1; [ -n "$group" ] && [ -f "$group/config/ai-config.json" ] && [ -f "$group/config/loopback-routes.json" ] && c=0
  check "ai: the app wrote the configuration and the loopback routes into the App Group" "$c" "(${group:-no group})"
  if [ -n "$group" ] && [ -f "$group/config/ai-config.json" ]; then
    cp "$group/config/ai-config.json" "$LOGS/ai-config.json"
    c=0; grep -qi "sk-mock" "$group/config/ai-config.json" && c=1
    check "ai: the configuration file holds no key" "$c"
    ls -l "$group/secrets" > "$LOGS/secrets-listing.txt" 2>&1 || true
  fi
  xcrun simctl launch --terminate-running-process "$UDID" "$APP_ID" -OCOpenAi >/dev/null 2>&1
  sleep 5
  shot "e2e-ai-settings"
  xcrun simctl launch --terminate-running-process "$UDID" "$APP_ID" -OCOpenPolicy openrouter >/dev/null 2>&1
  sleep 5
  shot "e2e-ai-policy"
  xcrun simctl terminate "$UDID" "$APP_ID" >/dev/null 2>&1 || true

  NAME_AI="ai: typo corrected and adopted, assistant then emoji key mid-stream (emoji wins), memory after the requests"
  if run_ui_test "ai" "OrangeCellUITests/KeyboardUITests/testAiRowCorrectsAssistsAndPrefersTheEmojiKey" fresh; then
    check "$NAME_AI" 0
  else
    check "$NAME_AI" 1 "(see ui-ai logs and screenshots)"
  fi
  collect_reports "AI"
  check_mock "ai"
  row "mock service stats" "$(curl -s "http://127.0.0.1:$MOCK_PORT/__stats" || echo unreachable)"

  NAME_SEC="ai: nothing is sent from a password field"
  if run_ui_test "ai-secure" "OrangeCellUITests/KeyboardUITests/testAiNeverSendsFromASecureField"; then
    check "$NAME_SEC" 0
  else
    check "$NAME_SEC" 1 "(see ui-ai-secure logs and screenshots)"
  fi
  check_mock "secure"

  # Full Access off again: the AI row says so in one line and nothing leaves the keyboard.
  if OC_FULL_ACCESS=off run_ui_test "settings-fullaccess-off" "OrangeCellUITests/EnableKeyboardUITests"; then
    check "Settings UI: Full Access off again" 0
  else
    check "Settings UI: Full Access off again" 1 "(see ui-settings-fullaccess-off logs)"
  fi
  seed_keyboards
  apply_keyboards
  before_off="$(mock_requests)"
  NAME_OFF="ai: without Full Access the AI row shows its hint and the keys do nothing"
  if run_ui_test "ai-off" "OrangeCellUITests/KeyboardUITests/testAiNeedsFullAccess"; then
    check "$NAME_OFF" 0
  else
    check "$NAME_OFF" 1 "(see ui-ai-off logs and screenshots)"
  fi
  after_off="$(mock_requests)"
  c=1; [ "$before_off" = "$after_off" ] && c=0
  check "ai: no request reached the service without Full Access" "$c" "(before $before_off, after $after_off)"
  kill "$MOCK_PID" 2>/dev/null || true
fi

if [ "$MODE" != "hosts" ] && [ "$MODE" != "ai" ]; then
# ---------------------------------------------------------------- phase A: no Full Access
NAME_A="phase A: typing through the real keyboard extension (nihao, sentence, backspace, 中/EN)"
if run_ui_test "typing" "OrangeCellUITests/KeyboardUITests/testRealExtensionTypesChineseAndEnglish"; then
  check "$NAME_A" 0
else
  check "$NAME_A" 1 "(see ui-typing logs and screenshots)"
fi
collect_reports "A"
list_userdb "A"
if [ -f "$LOGS/report-keyboard-A.json" ]; then
  fa="$(json_field "$LOGS/report-keyboard-A.json" fullAccess)"
  shared="$(json_field "$LOGS/report-keyboard-A.json" userDataShared)"
  running="$(json_field "$LOGS/report-keyboard-A.json" rimeRunning)"
  version="$(json_field "$LOGS/report-keyboard-A.json" rimeDataDictionary)"
  row "keyboard report (A)" "fullAccess=$fa userDataShared=$shared rimeRunning=$running dictionary=$version"
  row "keyboard start-up after it appeared (A, simulator)" "engine ready $(json_field "$LOGS/report-keyboard-A.json" engineReadyMs) ms, first candidates $(json_field "$LOGS/report-keyboard-A.json" firstCandidatesMs) ms, user dictionary $(json_field "$LOGS/report-keyboard-A.json" userDictionaryMode)"
  c=1; [ "$running" = "true" ] && c=0
  check "phase A: engine running inside the extension" "$c"
  c=1; [ "$shared" = "false" ] && c=0
  check "phase A: without Full Access the user dictionary is private" "$c" "(userDataShared=$shared)"
else
  check "phase A: keyboard report exists" 1 "(the extension never wrote report-keyboard.json)"
fi

if [ "$MODE" = "full" ]; then
  # ----------------------------------------------- phase A, second half: teach the keyboard a phrase
  NAME_L="phase A: learn 种过 without Full Access"
  if run_ui_test "learn" "OrangeCellUITests/KeyboardUITests/testLearnAPhrase" fresh; then
    check "$NAME_L" 0
  else
    check "$NAME_L" 1 "(see ui-learn logs and screenshots)"
  fi
  collect_reports "A2"
  USER_A="$(json_field "$LOGS/report-keyboard-A2.json" userDataDirectory)"

  # ------------------------------------------------------------ Full Access through Settings
  if OC_FULL_ACCESS=on run_ui_test "settings-fullaccess" "OrangeCellUITests/EnableKeyboardUITests"; then
    check "Settings UI: Allow Full Access" 0
  else
    check "Settings UI: Allow Full Access" 1 "(see ui-settings-fullaccess logs)"
  fi
  seed_keyboards
  apply_keyboards

  # ------------------------------ phase B: Full Access on, same phrase first, deployment, restart
  NAME_B="phase B: with Full Access 种过 is still first, the app deploys, the keyboard restarts, 种过 is still first"
  if run_ui_test "fullaccess" "OrangeCellUITests/KeyboardUITests/testLearnedPhraseSurvivesDeployAndKeyboardRestart"; then
    check "$NAME_B" 0
  else
    check "$NAME_B" 1 "(see ui-fullaccess logs and screenshots)"
  fi
  collect_reports "B"
  list_userdb "B"
  if [ -f "$LOGS/report-keyboard-B.json" ]; then
    fa="$(json_field "$LOGS/report-keyboard-B.json" fullAccess)"
    shared="$(json_field "$LOGS/report-keyboard-B.json" userDataShared)"
    running="$(json_field "$LOGS/report-keyboard-B.json" rimeRunning)"
    stamp="$(json_field "$LOGS/report-keyboard-B.json" deployStamp)"
    staging="$(json_field "$LOGS/report-keyboard-B.json" stagingDirectory)"
    user_b="$(json_field "$LOGS/report-keyboard-B.json" userDataDirectory)"
    row "keyboard report (B)" "fullAccess=$fa userDataShared=$shared rimeRunning=$running deployStamp=$stamp staging=${staging:+set}"
    c=1; [ "$fa" = "true" ] && c=0
    check "phase B: the keyboard runs with Full Access" "$c"
    c=1; [ "$shared" = "false" ] && [ -n "$user_b" ] && [ "$user_b" = "$USER_A" ] && c=0
    check "phase B: the live user dictionary is the same private folder as without Full Access" "$c" "(userDataShared=$shared)"
    c=1; [ -n "$staging" ] && c=0
    check "phase B: with Full Access the keyboard reads the app deployments from the App Group" "$c"
    # What the extension itself reports (report-keyboard.json).
    python3 - "$LOGS/report-keyboard-B.json" > "$LOGS/report-checks.txt" <<'PY'
import json, sys
report = json.load(open(sys.argv[1], encoding="utf8"))
modules = report.get("rimeModules") or []
store = [p for p in report.get("keyStorage") or [] if p.get("backend") == "encrypted-file"]
checks = [
    ("oc_core round trip inside the extension", report.get("ocCoreOK") is True),
    ("librime modules registered (lua, octagram, predict, qjs)", all(m in modules for m in ("lua", "octagram", "predict", "qjs"))),
    ("Rime data stamp readable and built by the linked librime", report.get("rimeDataBuiltWithLibrime") == report.get("rimeVersion")),
    ("the extension sees the app probe file (App Group shared)", report.get("peerProbe") is not None),
    ("encrypted-file key store readable across processes", bool(store) and store[0].get("crossProcessReadOK") is True),
]
for name, ok in checks:
    print(("PASS" if ok else "FAIL") + "\t" + name)
PY
    while IFS=$'\t' read -r verdict name; do
      c=1; [ "$verdict" = "PASS" ] && c=0
      check "phase B: $name" "$c"
    done < "$LOGS/report-checks.txt"
  else
    check "phase B: keyboard report exists" 1
  fi
  c=1
  if [ -n "${USER_A:-}" ] && ls "$USER_A"/*.userdb/CURRENT >/dev/null 2>&1; then c=0; fi
  check "phase B: the user dictionary files are in the keyboard private folder" "$c"
  # No password was set in the app, so nothing learned may lie readable in the shared folder.
  group="$(group_directory)"
  c=1; [ -z "$(find "$group" -name '*.userdb.txt' -o -name 'personal.tsv' 2>/dev/null)" ] && c=0
  check "phase B: no readable copy of the user dictionary in the App Group" "$c"

  # ------------------------------------------------ Full Access off again: the phrase is still first
  if OC_FULL_ACCESS=off run_ui_test "settings-fullaccess-off" "OrangeCellUITests/EnableKeyboardUITests"; then
    check "Settings UI: Full Access off again" 0
  else
    check "Settings UI: Full Access off again" 1 "(see ui-settings-fullaccess-off logs)"
  fi
  # Switching Full Access off in Settings can drop our keyboard from the enabled list: list it again.
  defaults_dump="$(xcrun simctl spawn "$UDID" defaults read -g AppleKeyboards 2>&1)"
  echo "$defaults_dump" > "$LOGS/keyboards-after-fullaccess-off.txt"
  seed_keyboards
  apply_keyboards
  NAME_C="phase C: Full Access off again, 种过 is still first"
  if run_ui_test "fullaccess-off" "OrangeCellUITests/KeyboardUITests/testLearnedPhraseIsFirst"; then
    check "$NAME_C" 0
  else
    check "$NAME_C" 1 "(see ui-fullaccess-off logs and screenshots)"
  fi
  collect_reports "C"
  if [ -f "$LOGS/report-keyboard-C.json" ]; then
    fa="$(json_field "$LOGS/report-keyboard-C.json" fullAccess)"
    user_c="$(json_field "$LOGS/report-keyboard-C.json" userDataDirectory)"
    c=1; [ "$fa" = "false" ] && [ "$user_c" = "$USER_A" ] && c=0
    check "phase C: Full Access off and the same private user dictionary folder" "$c" "(fullAccess=$fa)"
  fi
fi

fi

# ------------------------------------------------------------------ the app pages, for the screenshots
# The first launch introduces the custom model; any -OC argument skips that.
xcrun simctl launch --terminate-running-process "$UDID" "$APP_ID" >/dev/null 2>&1
sleep 4
shot "e2e-app-first-launch"
if run_ui_test "model" "OrangeCellUITests/ModelIntroductionUITests/testThePasswordComesOnlyAfterAgreeing" never; then
  check "the custom model is introduced first; the backup password comes only after agreeing" 0
else
  check "the custom model is introduced first; the backup password comes only after agreeing" 1 "(see ui-model logs and screenshots)"
fi
xcrun simctl launch --terminate-running-process "$UDID" "$APP_ID" -OCHome >/dev/null 2>&1
sleep 4
shot "e2e-app-home"
xcrun simctl launch --terminate-running-process "$UDID" "$APP_ID" -OCOpenLearning >/dev/null 2>&1
sleep 4
shot "e2e-app-learning"
xcrun simctl launch --terminate-running-process "$UDID" "$APP_ID" -OCOpenDiagnostics >/dev/null 2>&1
sleep 5
shot "e2e-app-diagnostics"
xcrun simctl launch --terminate-running-process "$UDID" "$APP_ID" -OCOpenLicenses >/dev/null 2>&1
sleep 4
shot "e2e-app-licenses"

# ------------------------------------------------------------------ memory gate
typing_mb="$(awk -F'	' '$1 == "typing" {print $2}' "$FOOTPRINTS" | head -n 1)"
worst_mb="$(awk -F'	' '$2 != "n/a" && $2 + 0 > m {m = $2 + 0} END {print m + 0}' "$FOOTPRINTS")"
samples="$(awk -F'	' '$2 != "n/a"' "$FOOTPRINTS" | wc -l | tr -d ' ')"
echo "${typing_mb:-n/a}" > "$OUT/footprint-keyboard-mb.txt"
# The gate is the highest of all samples (typing, learning, after a restart, the second host), not the first one.
if [ "$CONFIGURATION" = "Release" ]; then
  c=1
  if [ "${samples:-0}" -gt 0 ] && awk -v v="$worst_mb" -v b="$BUDGET" 'BEGIN { exit !(v + 0 <= b + 0) }'; then c=0; fi
  check "memory budget: the highest keyboard footprint of $samples samples <= $BUDGET MB" "$c" "(highest ${worst_mb:-n/a} MB; after typing ${typing_mb:-n/a} MB)"
else
  row "memory (Debug, information only)" "after typing ${typing_mb:-n/a} MB, highest ${worst_mb:-n/a} MB"
fi

# OS log and crash reports of the run
xcrun simctl spawn "$UDID" log show --last 30m --style compact \
  --predicate 'process == "OrangeCellKeyboard" OR process == "OrangeCell" OR subsystem == "com.apple.PlugInKit"' \
  2>/dev/null | tail -n 400 > "$LOGS/sim-oslog-tail.txt" || true
for crash in $(find "$HOME/Library/Logs/DiagnosticReports" -name 'OrangeCell*' -mmin -90 2>/dev/null | head -n 5); do
  cp "$crash" "$LOGS/crash-$(basename "$crash")"
done

row "failed checks" "$FAILURES"
exit "$FAILURES"
