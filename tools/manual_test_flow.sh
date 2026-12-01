#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Manual mouse/keyboard acceptance flow for the CPU Frequency widget.
#
# The user performs every pointer and keyboard action. This script only:
#   - backs up the applet configuration and installed popup QML;
#   - installs the tall popup temporarily and adds one temporary applet;
#   - takes a Spectacle screenshot after a countdown;
#   - restores the configuration and installed QML, restarting only
#     PlasmaShell to remove the temporary applet.
#
# It never restarts KWin, never closes user applications, never uses
# synthetic input, and never applies CPU frequency, governor, core, or turbo
# changes.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLUGIN_ID="io.github.cpufreq.plasma"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
APPLETSRC="$CONFIG_HOME/plasma-org.kde.plasma.desktop-appletsrc"
WINDOWEDRC="$CONFIG_HOME/plasmawindowedrc"
BACKUP="$(mktemp -d "${TMPDIR:-/tmp}/cpufreq-manual.XXXXXX")"
UI=""
UI_BACKUP="$BACKUP/FullRepresentation.qml"
SHOT=""
BASE_COUNT=0
ADDED=0
PATCHED=0
CLEANED=0
CPU_BEFORE=""
CPU_AFTER=""
KEYBOARD_OK="not checked"
MOUSE_OK="not checked"

usage() {
    cat <<'EOF'
Usage: ./tools/manual_test_flow.sh

Run this from a terminal in the real Plasma Wayland session. The script will
pause for you to perform the mouse and keyboard actions yourself.
EOF
}

die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

panel_count() {
    timeout 8 qdbus6 org.kde.plasmashell /PlasmaShell \
        org.kde.PlasmaShell.evaluateScript \
        'print("count=" + panels()[0].widgets().length);' 2>/dev/null \
        | sed -n 's/.*count=\([0-9][0-9]*\).*/\1/p' | head -n 1
}

cpu_snapshot() {
    sh "$ROOT/contents/bin/cpufreqctl" --json 2>/dev/null \
        | python3 -c 'import json,sys
s=json.load(sys.stdin)
print(s.get("governor"), s.get("limits", {}).get("min"), s.get("limits", {}).get("max"), (s.get("boost") or {}).get("enabled"), sum(1 for c in s.get("cores", []) if c.get("online")))'
}

stop_shell() {
    local pid
    pid="$(pgrep -x plasmashell | head -n 1 || true)"
    [ -n "$pid" ] || return 0
    kill -TERM "$pid" 2>/dev/null || true
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        sleep 0.5
        kill -0 "$pid" 2>/dev/null || return 0
    done
    kill -KILL "$pid" 2>/dev/null || true
}

start_shell() {
    if pgrep -x plasmashell >/dev/null 2>&1; then
        return 0
    fi
    setsid /usr/bin/plasmashell >"$BACKUP/plasmashell.log" 2>&1 < /dev/null &
    for _ in $(seq 1 20); do
        sleep 0.5
        if qdbus6 org.kde.plasmashell >/dev/null 2>&1; then
            return 0
        fi
    done
    return 1
}

restore_configs() {
    cp -a "$BACKUP/plasma-org.kde.plasma.desktop-appletsrc" "$APPLETSRC"
    cp -a "$BACKUP/plasmawindowedrc" "$WINDOWEDRC"
}

restore_ui() {
    if [ "$PATCHED" -eq 1 ] && [ -n "$UI" ] && [ -f "$UI_BACKUP" ]; then
        cp -a "$UI_BACKUP" "$UI"
    fi
}

cleanup() {
    [ "$CLEANED" -eq 0 ] || return 0
    CLEANED=1
    set +e
    printf '\n== cleanup ==\n'

    if [ "$ADDED" -eq 1 ]; then
        stop_shell
        restore_configs
        start_shell
        sleep 4
        # Plasma can rewrite a panel key during startup. Restore once more
        # after it has settled so the pre-test bytes win.
        if ! cmp -s "$BACKUP/plasma-org.kde.plasma.desktop-appletsrc" "$APPLETSRC"; then
            cp -a "$BACKUP/plasma-org.kde.plasma.desktop-appletsrc" "$APPLETSRC"
            sleep 3
        fi
    fi

    restore_ui

    local count
    count="$(panel_count || true)"
    printf 'panel widgets: %s (baseline %s)\n' "${count:-unknown}" "$BASE_COUNT"
    if grep -q "$PLUGIN_ID" "$APPLETSRC" 2>/dev/null; then
        printf 'WARNING: temporary applet reference remains in applet config\n'
    fi
    if [ -n "$count" ] && [ "$count" != "$BASE_COUNT" ]; then
        printf 'WARNING: panel widget count differs from baseline\n'
    fi

    if cmp -s "$BACKUP/plasma-org.kde.plasma.desktop-appletsrc" "$APPLETSRC"; then
        printf 'applet config: restored byte-for-byte\n'
    else
        printf 'WARNING: applet config differs from backup\n'
    fi
    if cmp -s "$BACKUP/plasmawindowedrc" "$WINDOWEDRC"; then
        printf 'plasmawindowedrc: restored byte-for-byte\n'
    else
        printf 'WARNING: plasmawindowedrc differs from backup\n'
    fi
    if [ -n "$UI" ] && cmp -s "$UI_BACKUP" "$UI"; then
        printf 'installed popup QML: restored byte-for-byte\n'
    else
        printf 'WARNING: installed popup QML differs from backup\n'
    fi

    CPU_AFTER="$(cpu_snapshot || true)"
    if [ -n "$CPU_BEFORE" ] && [ "$CPU_BEFORE" = "$CPU_AFTER" ]; then
        printf 'CPU state unchanged: %s\n' "$CPU_AFTER"
    else
        printf 'WARNING: CPU state changed (before: %s, after: %s)\n' \
            "${CPU_BEFORE:-unknown}" "${CPU_AFTER:-unknown}"
    fi

    if [ -d "$ROOT" ] && [ -f "$ROOT/tests/verify_package.py" ]; then
        python3 "$ROOT/tests/verify_package.py" || true
    fi
    printf 'manual screenshot: %s\n' "${SHOT:-not captured}"
    printf 'backup directory: %s\n' "$BACKUP"
}

trap 'status=$?; cleanup; exit "$status"' EXIT INT TERM

[ -t 0 ] || die "run this from an interactive terminal"
command -v qdbus6 >/dev/null 2>&1 || die "qdbus6 is required"
command -v spectacle >/dev/null 2>&1 || die "spectacle is required"
command -v kpackagetool6 >/dev/null 2>&1 || die "kpackagetool6 is required"
pgrep -x plasmashell >/dev/null 2>&1 || die "PlasmaShell is not running"

[ -f "$APPLETSRC" ] || die "missing $APPLETSRC"
[ -f "$WINDOWEDRC" ] || die "missing $WINDOWEDRC"

cp -a "$APPLETSRC" "$BACKUP/plasma-org.kde.plasma.desktop-appletsrc"
cp -a "$WINDOWEDRC" "$BACKUP/plasmawindowedrc"

if grep -q "$PLUGIN_ID" "$APPLETSRC"; then
    die "the CPU Frequency applet is already present; remove it before running this flow"
fi

BASE_COUNT="$(panel_count || true)"
[ -n "$BASE_COUNT" ] || die "could not read the panel widget count"
[ "$BASE_COUNT" -gt 0 ] || die "panel widget count is zero"

CPU_BEFORE="$(cpu_snapshot || true)"

PACKAGE_PATH="$(kpackagetool6 -t Plasma/Applet -s "$PLUGIN_ID" 2>/dev/null \
    | sed -n 's/^[[:space:]]*Path:[[:space:]]*//p' | head -n 1)"
if [ -z "$PACKAGE_PATH" ]; then
    PACKAGE_PATH="$HOME/.local/share/plasma/plasmoids/$PLUGIN_ID"
fi
UI="$PACKAGE_PATH/contents/ui/FullRepresentation.qml"
[ -f "$UI" ] || die "installed FullRepresentation.qml not found: $UI"
cp -a "$UI" "$UI_BACKUP"

# Make the popup tall before the temporary applet is created.
sed -i \
    -e 's/Layout.preferredHeight: Kirigami.Units.gridUnit \* 27/Layout.preferredHeight: Kirigami.Units.gridUnit * 60/' \
    -e 's/Layout.maximumHeight: Kirigami.Units.gridUnit \* 42/Layout.maximumHeight: Kirigami.Units.gridUnit * 60/' \
    "$UI"
PATCHED=1
grep -q 'Layout.preferredHeight: Kirigami.Units.gridUnit \* 60' "$UI" \
    || die "could not install the tall popup layout"
grep -q 'Layout.maximumHeight: Kirigami.Units.gridUnit \* 60' "$UI" \
    || die "could not install the tall popup height"

printf '\n== setup ==\n'
printf 'panel baseline: %s widgets\n' "$BASE_COUNT"
printf 'CPU baseline: %s\n' "${CPU_BEFORE:-unavailable}"

# Add exactly one temporary applet; remove it only by restoring config and
# reloading PlasmaShell in cleanup.
timeout 15 qdbus6 org.kde.plasmashell /PlasmaShell \
    org.kde.PlasmaShell.evaluateScript \
    'var p = panels()[0]; var a = p.addWidget("io.github.cpufreq.plasma"); print("added=" + a.id);' \
    >/dev/null
sleep 3
NEW_COUNT="$(panel_count || true)"
if [ -z "$NEW_COUNT" ] || [ "$NEW_COUNT" -le "$BASE_COUNT" ]; then
    die "temporary CPU Frequency applet was not added"
fi
ADDED=1
printf 'temporary applet added; panel now has %s widgets\n' "$NEW_COUNT"

cat <<'EOF'

== mouse capture ==
1. Click the temporary "CPU Frequency" item in the panel with your mouse.
2. Leave the popup open and do not focus this terminal.
3. The screenshot will be taken automatically in 8 seconds after you arm it.
EOF
read -r -p "Press Enter when you are ready to click the CPU Frequency item: " _
printf 'Capturing in 8 seconds; click the item now and leave the popup open.\n'
sleep 8
mkdir -p "$ROOT/dist"
SHOT="$ROOT/dist/manual-popup-$(date +%Y%m%d-%H%M%S).png"
if ! timeout 30 spectacle -f -b -n -o "$SHOT" >/dev/null 2>&1; then
    die "Spectacle could not capture the popup"
fi
printf 'saved screenshot: %s\n' "$SHOT"

cat <<'EOF'

== visual checklist ==
Check that the popup shows:
  - CPU model, driver, load and status in the header;
  - 24 per-core bars with differing live frequencies;
  - the governor combo;
  - the userspace selector only if the current governor is userspace;
  - min/max limits 1.20-3.50 GHz on this machine;
  - 24 core switches, with cpu0 fixed;
  - turbo state matching the real boost state;
  - the Profiles section.

Do not activate Apply, a slider, a governor, a core switch or turbo.
EOF
read -r -p "Press Enter after inspecting the screenshot: " _

cat <<'EOF'

== mouse close test ==
Click outside the popup to close it, then return to this terminal.
EOF
read -r -p "Press Enter after the popup is closed by your mouse click: " _
MOUSE_OK="yes"

cat <<'EOF'

== keyboard test ==
Click the CPU Frequency item again to reopen it.
Press Tab a few times to move focus, then press Escape to close the popup.
Do not press Enter on any control.
EOF
read -r -p "Did Escape close the popup? [y/N]: " keyboard_answer
case "${keyboard_answer,,}" in
    y|yes) KEYBOARD_OK="yes" ;;
    *) KEYBOARD_OK="no" ;;
esac

printf '\n== manual result ==\n'
printf 'mouse open/capture/close: %s\n' "$MOUSE_OK"
printf 'keyboard Tab/Escape close: %s\n' "$KEYBOARD_OK"
printf 'screenshot: %s\n' "$SHOT"

if [ "$KEYBOARD_OK" != "yes" ]; then
    printf 'The keyboard check did not pass. Cleanup will still restore the panel.\n'
fi
