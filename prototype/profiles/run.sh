#!/usr/bin/env bash
set -euo pipefail

if [[ "${MUDA_NESTED:-}" != "1" ]]; then
    echo "ERROR: refusing to run unless MUDA_NESTED=1 (run inside an already nested Hyprland session)." >&2
    exit 2
fi

# MUDA_NESTED is only a promise. A login session keeps its runtime directory under /run/user, a nested one must not.
if [[ "$(realpath -m "${XDG_RUNTIME_DIR:-/run/user}")" == /run/user* ]]; then
    echo "ERROR: this is the real desktop session (XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-unset}); refusing." >&2
    exit 2
fi

cmd="${1:-}"
if [[ "$cmd" != "stress" ]]; then
    echo "Usage: MUDA_NESTED=1 $0 stress" >&2
    exit 2
fi

for bin in qs hyprctl jq; do
    if ! command -v "$bin" >/dev/null 2>&1; then
        echo "ERROR: missing required command: $bin" >&2
        exit 1
    fi
done

if [[ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
    echo "ERROR: HYPRLAND_INSTANCE_SIGNATURE is not set; run inside a nested Hyprland session." >&2
    exit 1
fi

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="$(mktemp -t muda-profiles-stress.XXXXXX.log)"
TEST_PROFILES_DIR="$(mktemp -d -t muda-profiles-extra.XXXXXX)"
LOCK_FLAG_FILE="$(mktemp -t muda-profiles-lock.XXXXXX)"
echo 0 >"$LOCK_FLAG_FILE"
QS_PID=""
FAILED=0

cleanup() {
    if [[ -n "$QS_PID" ]] && kill -0 "$QS_PID" 2>/dev/null; then
        kill "$QS_PID" 2>/dev/null || true
        wait "$QS_PID" 2>/dev/null || true
    fi
    if [[ "$FAILED" -ne 0 && -f "$LOG_FILE" ]]; then
        echo "--- quickshell log tail ---" >&2
        tail -n 40 "$LOG_FILE" >&2 || true
    fi
    rm -f "$LOG_FILE" "$LOCK_FLAG_FILE"
    rm -rf "$TEST_PROFILES_DIR"
}
trap cleanup EXIT INT TERM

fail() {
    FAILED=1
    echo "FAIL: $*" >&2
    exit 1
}

# Create temporary negative-test profiles (unknown key + inheritance cycle) in MUDA_PROFILES_DIR.
cat >"$TEST_PROFILES_DIR/bad-key.json" <<'JSON'
{
  "extends": "default",
  "unexpectedKey": true
}
JSON

cat >"$TEST_PROFILES_DIR/cycle-a.json" <<'JSON'
{
  "extends": "cycle-b"
}
JSON

cat >"$TEST_PROFILES_DIR/cycle-b.json" <<'JSON'
{
  "extends": "cycle-a"
}
JSON

cat >"$TEST_PROFILES_DIR/wrong-lock.json" <<'JSON'
{
  "extends": "default",
  "slots": {
    "lock": {
      "impl": "panelwindow"
    }
  }
}
JSON

snapshot_layers() {
    hyprctl -j layers | jq -S '
        to_entries | sort_by(.key) | map({
            monitor: .key,
            layers: (
                (.value.levels // {})
                | to_entries
                | sort_by(.key)
                | map(.key as $lvl | (.value // []) | map({level: $lvl, namespace, x, y, w, h}))
                | add // []
                | sort_by([.level, .namespace, .x, .y, .w, .h])
            )
        })
    '
}

snapshot_reserved() {
    hyprctl -j monitors | jq -S 'sort_by(.name) | map({name, reserved})'
}

proto_layers_summary() {
    hyprctl -j layers | jq -S '
        to_entries | sort_by(.key) | map({
            monitor: .key,
            proto: (
                (.value.levels // {})
                | to_entries
                | map((.value // []) | map(select(.namespace | startswith("muda-proto-")) | .namespace))
                | add // []
                | sort
            )
        })
    '
}

# The desktop icons are one engine for every style (shell/pieces/desktop), so its layer has one name
expected_proto_layers_json() {
    case "$1" in
        default|broken-lock|wrong-lock) echo '["muda-proto-bar-default"]' ;;
        nothing) echo '["muda-proto-bar-nothing","muda-proto-desktop","muda-proto-launcher-nothing"]' ;;
        windows) echo '["muda-proto-bar-windows","muda-proto-desktop","muda-proto-launcher-windows"]' ;;
        windows-red)
            local pwr_impl
            pwr_impl="$(jq -r '.slots.power.impl // "default"' "$SCRIPT_DIR/profiles/windows.json")"
            jq -cn --arg p "muda-proto-power-${pwr_impl}" '["muda-proto-bar-windows", "muda-proto-desktop", $p] | sort'
            ;;
        mixed) echo '["muda-proto-bar-nothing","muda-proto-desktop"]' ;;
        *) fail "unknown expected_proto_layers_json for profile '$1'" ;;
    esac
}

screens_with_open_panel_json() {
    case "$1" in
        nothing) echo "{\"launcher\":$MONITOR_COUNT,\"power\":0}" ;;
        windows) echo '{"launcher":1,"power":0}' ;;
        windows-red) echo "{\"launcher\":0,\"power\":$MONITOR_COUNT}" ;;
        default|mixed|broken-lock|wrong-lock) echo '{"launcher":0,"power":0}' ;;
        *) fail "unknown screens_with_open_panel_json for profile '$1'" ;;
    esac
}

expected_delta_json() {
    local t
    case "$1" in
        default|broken-lock|wrong-lock)
            t="$(jq -r '.slots.bar.tokens.thickness // 44' "$SCRIPT_DIR/profiles/default.json")"
            echo "[$t, 0, 0, 0]"
            ;;
        nothing|mixed)
            t="$(jq -r '.slots.bar.tokens.thickness // 28' "$SCRIPT_DIR/profiles/nothing.json")"
            echo "[$t, 0, 0, 0]" # the rail on the left
            ;;
        windows|windows-red)
            t="$(jq -r '.slots.bar.tokens.thickness // 48' "$SCRIPT_DIR/profiles/windows.json")"
            echo "[0, 0, 0, $t]"
            ;;
        *) fail "unknown expected_delta_json for profile '$1'" ;;
    esac
}

qs_ipc() {
    qs ipc --pid "$QS_PID" call profile "$@"
}

wait_ready() {
    local expected="$1"
    local expected_mons="$2"
    local max_attempts="${3:-60}"
    local open_slots
    open_slots="$(screens_with_open_panel_json "$expected")"
    local status_json=""
    local attempt

    for attempt in $(seq 1 "$max_attempts"); do
        if ! kill -0 "$QS_PID" 2>/dev/null; then
            fail "quickshell process exited unexpectedly while waiting for profile '$expected'"
        fi
        if status_json="$(qs_ipc status 2>/dev/null)"; then
            if jq -e --arg prof "$expected" --argjson mons "$expected_mons" --argjson open "$open_slots" '
                .profile == $prof
                and .state == "ready"
                and ((.monitors | keys | sort) == $mons)
                and ([.monitors[] | (
                    .surfaces.bar.loaded == true
                    and .surfaces.bar.visible == true
                    and .surfaces.bar.backingWindowVisible == true
                    and .surfaces.launcher.loaded == true
                    and .surfaces.launcher.backingWindowVisible == .surfaces.launcher.visible
                    and .surfaces.power.loaded == true
                    and .surfaces.power.backingWindowVisible == .surfaces.power.visible
                )] | all)
                and ([.monitors[].surfaces.launcher | select(.visible)] | length) == $open.launcher
                and ([.monitors[].surfaces.power | select(.visible)] | length) == $open.power
            ' >/dev/null 2>&1 <<<"$status_json"; then
                return 0
            fi
        fi
        sleep 0.05
    done

    fail "timed out waiting for status ready on profile '$expected' (last status: $status_json)"
}

wait_hypr_profile() {
    local profile="$1"
    local base_reserved="$2"
    local expected_layers delta expected_reserved
    expected_layers="$(expected_proto_layers_json "$profile")"
    delta="$(expected_delta_json "$profile")"
    expected_reserved="$(jq -S --argjson d "$delta" '
        map({
            name,
            reserved: [
                (.reserved[0] + $d[0]),
                (.reserved[1] + $d[1]),
                (.reserved[2] + $d[2]),
                (.reserved[3] + $d[3])
            ]
        })
    ' <<<"$base_reserved")"

    local attempt cur_reserved cur_proto
    for attempt in $(seq 1 40); do
        cur_reserved="$(snapshot_reserved)"
        cur_proto="$(proto_layers_summary)"
        if [[ "$cur_reserved" == "$expected_reserved" ]] && jq -e --argjson layers "$expected_layers" --arg profile "$profile" '
            "muda-proto-launcher-windows" as $start
            | if $profile == "windows" then
                ([.[].proto[] | select(. == $start)] | length) == 1
                and ([.[] | (.proto - [$start, "muda-proto-launcher-backdrop-windows"]) == ($layers - [$start])] | all)
            else
                length > 0 and ([.[].proto == $layers] | all)
            end
        ' >/dev/null 2>&1 <<<"$cur_proto"; then
            return 0
        fi
        sleep 0.05
    done

    echo "Expected reserved: $expected_reserved" >&2
    echo "Actual reserved:   $cur_reserved" >&2
    echo "Expected proto layers: $expected_layers" >&2
    echo "Actual proto layers:   $cur_proto" >&2
    fail "hyprctl layers/reserved mismatch for profile '$profile'"
}

MONITOR_NAMES="$(hyprctl -j monitors | jq -c 'map(.name) | sort')"
MONITOR_COUNT="$(jq 'length' <<<"$MONITOR_NAMES")"
if [[ "$MONITOR_COUNT" -lt 1 ]]; then
    fail "no monitors reported by hyprctl -j monitors"
fi

PRE_START_LAYERS="$(snapshot_layers)"
PRE_START_RESERVED="$(snapshot_reserved)"

# Auto-open launcher on nothing/windows and power on windows-red (inherited profile) so switches
# exercise live teardown of both mapped launchers and the third slot (power).
echo "Starting Quickshell profile prototype on $MONITOR_COUNT monitor(s): $MONITOR_NAMES"
# The services use Muda's own module, as they do in the real shell (bin/muda)
QML="$(realpath -m "$SCRIPT_DIR/../../build/prefix/lib/qt6/qml")"
QML_IMPORT_PATH="$QML" QML2_IMPORT_PATH="$QML" \
MUDA_PROFILE=default \
MUDA_PROFILES_DIR="$TEST_PROFILES_DIR" \
MUDA_TEST_LOCK_FILE="$LOCK_FLAG_FILE" \
MUDA_TEST_OPEN_SLOTS="nothing:launcher,windows:launcher,windows-red:power" \
    qs -p "$SCRIPT_DIR" >"$LOG_FILE" 2>&1 &
QS_PID=$!

wait_ready "default" "$MONITOR_NAMES"
wait_hypr_profile "default" "$PRE_START_RESERVED"

BEFORE_LAYERS="$(snapshot_layers)"
BEFORE_RESERVED="$(snapshot_reserved)"

# 10-step cycle x 5 = 50 switches (35 valid across default/nothing/windows/windows-red/mixed + 15 broken rollbacks),
# including switches while launcher or power is mapped, ending back on "default".
CYCLE=(nothing broken windows broken windows-red mixed default broken windows default)
PREV_PROFILE="default"
STEP=0

for round in 1 2 3 4 5; do
    for target in "${CYCLE[@]}"; do
        STEP=$((STEP + 1))
        reply="$(qs_ipc switchTo "$target")" || fail "step $STEP: IPC switchTo '$target' failed"
        cur="$(qs_ipc current)" || fail "step $STEP: IPC current failed"

        if [[ "$target" == "broken" ]]; then
            if ! jq -e --arg prev "$PREV_PROFILE" '
                .ok == false and .profile == $prev and (.error | length > 0)
            ' >/dev/null 2>&1 <<<"$reply"; then
                fail "step $STEP: expected broken switch to fail and keep '$PREV_PROFILE', got: $reply"
            fi
            if [[ "$cur" != "$PREV_PROFILE" ]]; then
                fail "step $STEP: current() returned '$cur', expected '$PREV_PROFILE' after broken switch"
            fi
            wait_ready "$PREV_PROFILE" "$MONITOR_NAMES"
            wait_hypr_profile "$PREV_PROFILE" "$PRE_START_RESERVED"
        else
            if ! jq -e --arg prof "$target" '.ok == true and .profile == $prof' >/dev/null 2>&1 <<<"$reply"; then
                fail "step $STEP: switchTo '$target' returned unexpected reply: $reply"
            fi
            if [[ "$cur" != "$target" ]]; then
                fail "step $STEP: current() returned '$cur', expected '$target'"
            fi
            wait_ready "$target" "$MONITOR_NAMES"
            wait_hypr_profile "$target" "$PRE_START_RESERVED"
            PREV_PROFILE="$target"
        fi
    done
    echo "Completed round $round/5 ($STEP/50 switches)"
done

AFTER_LAYERS="$(snapshot_layers)"
AFTER_RESERVED="$(snapshot_reserved)"
FINAL_STATUS="$(qs_ipc status)"

if [[ "$BEFORE_LAYERS" != "$AFTER_LAYERS" ]]; then
    echo "Before layers: $BEFORE_LAYERS" >&2
    echo "After layers:  $AFTER_LAYERS" >&2
    fail "layer surfaces differ before vs after 50 switches"
fi

if [[ "$BEFORE_RESERVED" != "$AFTER_RESERVED" ]]; then
    echo "Before reserved: $BEFORE_RESERVED" >&2
    echo "After reserved:  $AFTER_RESERVED" >&2
    fail "reserved space differs before vs after 50 switches"
fi

if ! jq -e '.profile == "default" and .state == "ready" and .switchCount == 36 and .rollbackCount == 15' >/dev/null 2>&1 <<<"$FINAL_STATUS"; then
    fail "unexpected final status counters: $FINAL_STATUS"
fi

# Verify unknown-key and inheritance-cycle rejection.
echo "Testing unknown-key and inheritance-cycle rejection..."
bad_key_reply="$(qs_ipc switchTo bad-key)" || fail "IPC switchTo 'bad-key' failed"
if ! jq -e '.ok == false and .profile == "default" and (.error | contains("unknown key"))' >/dev/null 2>&1 <<<"$bad_key_reply"; then
    fail "expected bad-key to fail with unknown key error, got: $bad_key_reply"
fi

cycle_reply="$(qs_ipc switchTo cycle-a)" || fail "IPC switchTo 'cycle-a' failed"
if ! jq -e '.ok == false and .profile == "default" and (.error | contains("cycle"))' >/dev/null 2>&1 <<<"$cycle_reply"; then
    fail "expected cycle-a to fail with cycle error, got: $cycle_reply"
fi

# Verify engine-owned stub lock fallback on broken lock part + switchTo refusal while locked.
echo "Testing broken lock part fallback and switchTo refusal while locked..."
broken_lock_reply="$(qs_ipc switchTo broken-lock)" || fail "IPC switchTo 'broken-lock' failed"
if ! jq -e '.ok == true and .profile == "broken-lock"' >/dev/null 2>&1 <<<"$broken_lock_reply"; then
    fail "expected broken-lock to commit with built-in lock fallback, got: $broken_lock_reply"
fi
wait_ready "broken-lock" "$MONITOR_NAMES"
wait_hypr_profile "broken-lock" "$PRE_START_RESERVED"

BROKEN_LOCK_STATUS="$(qs_ipc status)"
if ! jq -e '.global.lock.hosted == true and .global.lock.loaded == true and .global.lock.usingBuiltinFallback == true and (.global.lock.error | length > 0)' >/dev/null 2>&1 <<<"$BROKEN_LOCK_STATUS"; then
    fail "expected stub lock built-in fallback on broken-lock, got: $BROKEN_LOCK_STATUS"
fi

# Verify non-Item lock part (PanelWindow) is also rejected by StubLockHost -> built-in fallback.
wrong_lock_reply="$(qs_ipc switchTo wrong-lock)" || fail "IPC switchTo 'wrong-lock' failed"
if ! jq -e '.ok == true and .profile == "wrong-lock"' >/dev/null 2>&1 <<<"$wrong_lock_reply"; then
    fail "expected wrong-lock to commit with built-in lock fallback, got: $wrong_lock_reply"
fi
wait_ready "wrong-lock" "$MONITOR_NAMES"
wait_hypr_profile "wrong-lock" "$PRE_START_RESERVED"

WRONG_LOCK_STATUS="$(qs_ipc status)"
if ! jq -e '.global.lock.hosted == true and .global.lock.loaded == true and .global.lock.usingBuiltinFallback == true and (.global.lock.error | contains("not a ready Item"))' >/dev/null 2>&1 <<<"$WRONG_LOCK_STATUS"; then
    fail "expected stub lock to reject PanelWindow lock part, got: $WRONG_LOCK_STATUS"
fi

echo 1 >"$LOCK_FLAG_FILE"
locked_reply="$(qs_ipc switchTo nothing)" || fail "IPC switchTo while locked failed"
if ! jq -e '.ok == false and .profile == "wrong-lock" and (.error | contains("locked"))' >/dev/null 2>&1 <<<"$locked_reply"; then
    fail "expected switchTo to be refused while locked, got: $locked_reply"
fi
if [[ "$(qs_ipc current)" != "wrong-lock" ]]; then
    fail "profile changed while locked"
fi
echo 0 >"$LOCK_FLAG_FILE"

restore_default="$(qs_ipc switchTo default)" || fail "IPC switchTo default after unlock failed"
if ! jq -e '.ok == true and .profile == "default"' >/dev/null 2>&1 <<<"$restore_default"; then
    fail "expected switchTo default to succeed after unlock, got: $restore_default"
fi
wait_ready "default" "$MONITOR_NAMES"
wait_hypr_profile "default" "$PRE_START_RESERVED"

UNLOCKED_STATUS="$(qs_ipc status)"
if ! jq -e '.global.lock.usingBuiltinFallback == false and .global.lock.impl == "default"' >/dev/null 2>&1 <<<"$UNLOCKED_STATUS"; then
    fail "expected default lock content to restore after switching back, got: $UNLOCKED_STATUS"
fi

# Verify 2 s watchdog rollback when a profile commits a bar that never maps.
echo "Testing 2 s map-timeout rollback with profile 'stalled'..."
stalled_reply="$(qs_ipc switchTo stalled)" || fail "IPC switchTo 'stalled' failed"
if ! jq -e '.ok == true and .profile == "stalled" and .state == "committing"' >/dev/null 2>&1 <<<"$stalled_reply"; then
    fail "expected stalled switch to enter committing state, got: $stalled_reply"
fi

wait_ready "default" "$MONITOR_NAMES" 80
wait_hypr_profile "default" "$PRE_START_RESERVED"

POST_TIMEOUT_STATUS="$(qs_ipc status)"
POST_TIMEOUT_LAYERS="$(snapshot_layers)"
POST_TIMEOUT_RESERVED="$(snapshot_reserved)"

if ! jq -e '.profile == "default" and .state == "ready" and (.lastError | contains("did not map within 2000 ms"))' >/dev/null 2>&1 <<<"$POST_TIMEOUT_STATUS"; then
    fail "unexpected status after 2 s watchdog rollback: $POST_TIMEOUT_STATUS"
fi

if [[ "$BEFORE_LAYERS" != "$POST_TIMEOUT_LAYERS" ]]; then
    fail "layer surfaces differ after 2 s watchdog rollback"
fi

if [[ "$BEFORE_RESERVED" != "$POST_TIMEOUT_RESERVED" ]]; then
    fail "reserved space differs after 2 s watchdog rollback"
fi

# Stop Quickshell and verify compositor returns cleanly to pre-start state.
kill "$QS_PID" 2>/dev/null || true
wait "$QS_PID" 2>/dev/null || true
QS_PID=""

for attempt in $(seq 1 30); do
    POST_STOP_LAYERS="$(snapshot_layers)"
    POST_STOP_RESERVED="$(snapshot_reserved)"
    if [[ "$POST_STOP_LAYERS" == "$PRE_START_LAYERS" && "$POST_STOP_RESERVED" == "$PRE_START_RESERVED" ]]; then
        break
    fi
    sleep 0.05
done

if [[ "$POST_STOP_LAYERS" != "$PRE_START_LAYERS" ]]; then
    fail "layer surfaces leaked after stopping Quickshell"
fi

if [[ "$POST_STOP_RESERVED" != "$PRE_START_RESERVED" ]]; then
    fail "reserved space leaked after stopping Quickshell"
fi

echo "PASS: 50 switches (bar, launcher, power, inherited windows-red, broken) + unknown-key/cycle + stub-lock fallback/refusal + 2 s timeout rollback across $MONITOR_COUNT monitor(s)."
