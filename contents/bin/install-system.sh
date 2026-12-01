#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Fixed-purpose privileged installer for the Plasma CPUFreq widget.
#
# This script is shipped inside the .plasmoid and is invoked by the widget
# through pkexec after an explicit user action. It accepts no arguments and
# installs exactly the bundled helper and polkit action. It is intentionally
# not a general-purpose installer.

set -euo pipefail

HELPER_PATH="/usr/local/libexec/cpufreq-widget/cpufreqctl"
POLICY_PATH="/usr/share/polkit-1/actions/io.github.kde.plasma.cpufreq.policy"

if [ "$#" -ne 0 ]; then
    echo "error: install-system.sh takes no arguments" >&2
    exit 2
fi

if [ "$(id -u)" != "0" ]; then
    echo "error: installing the CPU controls requires administrator privileges" >&2
    echo "       The widget runs this installer through pkexec." >&2
    exit 1
fi

SELF_DIR="$(dirname "$(readlink -f "$0")")"

for source in "$SELF_DIR/cpufreqctl" "$SELF_DIR/org.kde.plasma.cpufreq.policy"; do
    if [ ! -f "$source" ]; then
        echo "error: bundled system file is missing: $source" >&2
        exit 1
    fi
done

install -D -o root -g root -m 0755 "$SELF_DIR/cpufreqctl" "$HELPER_PATH"
install -D -o root -g root -m 0644 "$SELF_DIR/org.kde.plasma.cpufreq.policy" "$POLICY_PATH"

echo "Installed CPU control helper: $HELPER_PATH"
echo "Installed polkit action: $POLICY_PATH"
echo "CPU controls are now enabled."
