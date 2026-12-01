#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DOMAIN="plasma_applet_io.github.cpufreq.plasma"
OUTPUT="$ROOT/contents/locale"

for po in "$ROOT"/translate/*.po; do
    [ -f "$po" ] || continue
    language="$(basename "$po" .po)"
    target="$OUTPUT/$language/LC_MESSAGES/$DOMAIN.mo"
    mkdir -p "$(dirname "$target")"
    msgfmt --check -o "$target" "$po"
    echo "wrote $target"
done
