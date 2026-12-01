#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/../.."

./tests/headless/check_config_keys.py

live=$(bash contents/bin/cpufreqctl --json)
read -r load1 load5 load15 < <(printf '%s' "$live" | python3 -c 'import json,sys; d=json.load(sys.stdin)["load"]; print(d["load1"], d["load5"], d["load15"])')
printf 'LIVE_HELPER_LOAD=%s %s %s\n' "$load1" "$load5" "$load15"

run_qml() {
    local name="$1"
    local file="$2"
    shift 2
    local log="tests/headless/${name}.log"
    set +e
    timeout 20 env QT_QPA_PLATFORM=offscreen qml6 -platform offscreen "$file" -- "$@" > "$log" 2>&1
    local status=$?
    set -e
    grep -E 'HARNESS (PASS|FAIL)|HARNESS_CASES|HARNESS_RESULT|HARNESS_ERROR' "$log" || cat "$log"
    printf '%s_EXIT=%s\n' "$name" "$status"
    return "$status"
}

run_qml compact tests/headless/compact_harness.qml
run_qml power tests/headless/power_harness.qml
run_qml fallback tests/headless/fallback_harness.qml
run_qml tooltip tests/headless/tooltip_harness.qml "$load1" "$load5" "$load15"
run_qml full tests/headless/full_harness.qml "$load1" "$load5" "$load15"
run_qml config tests/headless/config_harness.qml

mkdir -p tests/headless/renders
render_log="/tmp/cpufreq-render.log"
set +e
timeout 30 env QT_QPA_PLATFORM=offscreen qml6 -platform offscreen tests/headless/render_surfaces.qml > "$render_log" 2>&1
render_status=$?
set -e
grep -E 'RENDER_(META|SAVED|DONE|ERROR)' "$render_log" | tail -n 25 || cat "$render_log"
python3 tests/headless/analyze_renders.py "$render_log"
printf 'render_EXIT=%s\n' "$render_status"
if [ "$render_status" -ne 0 ]; then exit "$render_status"; fi

printf 'HEADLESS_ALL_PASS\n'
