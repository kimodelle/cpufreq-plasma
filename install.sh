#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Installs the Plasma CPUFreq widget.
#
#   ./install.sh            install/upgrade the plasmoid for the current user
#   sudo ./install.sh --system
#                           install the privileged helper and polkit action
#   sudo ./install.sh --uninstall-system
#                           remove the privileged helper and polkit action

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ID="io.github.cpufreq.plasma"
HELPER_PATH="/usr/local/libexec/cpufreq-widget/cpufreqctl"
POLICY_PATH="/usr/share/polkit-1/actions/io.github.kde.plasma.cpufreq.policy"

usage() {
    cat <<EOF
Usage:
  ./install.sh                 install or upgrade the applet for the current user
  sudo ./install.sh --system   install the privileged helper and polkit action
  sudo ./install.sh --uninstall-system
                               remove the privileged helper and polkit action
  ./install.sh --help          show this help
EOF
}

require_root() {
    if [ "$(id -u)" != "0" ]; then
        echo "error: $1 requires root; run it with sudo" >&2
        exit 1
    fi
}

install_user() {
    if [ ! -f "$ROOT/metadata.json" ] || [ ! -d "$ROOT/contents" ]; then
        echo "error: the full widget source tree is required for the default install" >&2
        exit 1
    fi
    if ! command -v kpackagetool6 >/dev/null 2>&1; then
        echo "error: kpackagetool6 is required" >&2
        exit 1
    fi
    if kpackagetool6 -t Plasma/Applet -s "$PLUGIN_ID" >/dev/null 2>&1; then
        kpackagetool6 -t Plasma/Applet -u "$ROOT"
    else
        kpackagetool6 -t Plasma/Applet -i "$ROOT"
    fi
    echo "Installed $PLUGIN_ID. Add it from Panel > Add Widgets (search for \"CPU Frequency\")."
    if [ ! -x "$HELPER_PATH" ] || [ ! -f "$POLICY_PATH" ]; then
        echo "Monitoring works now. To enable governor, limits, boost, core and irqbalance changes, use"
        echo "the widget's \"Enable CPU controls…\" button, or run:"
        echo "    sudo $ROOT/install.sh --system"
    fi
}

install_system() {
    if [ "$#" -ne 0 ]; then
        echo "error: --system takes no further arguments" >&2
        exit 2
    fi
    if [ ! -f "$ROOT/contents/bin/install-system.sh" ]; then
        echo "error: bundled system installer is missing" >&2
        exit 1
    fi
    exec bash "$ROOT/contents/bin/install-system.sh"
}

uninstall_system() {
    if [ "$#" -ne 0 ]; then
        echo "error: --uninstall-system takes no further arguments" >&2
        exit 2
    fi
    require_root "--uninstall-system"
    rm -f "$HELPER_PATH" "$POLICY_PATH"
    rmdir "$(dirname "$HELPER_PATH")" 2>/dev/null || true
    echo "Removed helper and polkit action. The widget keeps working as a monitor."
}

case "${1:-}" in
    "") install_user ;;
    --system) shift; install_system "$@" ;;
    --uninstall-system) shift; uninstall_system "$@" ;;
    --help|-h) usage ;;
    *) echo "error: unknown option $1" >&2; usage >&2; exit 2 ;;
esac
