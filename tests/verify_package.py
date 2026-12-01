#!/usr/bin/env python3
"""Verify that the installed plasmoid matches this source tree."""

import hashlib
import os
import pathlib
import re
import shutil
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
PLUGIN_ID = "io.github.cpufreq.plasma"
IGNORED = {".freebuff", "dist", "translate", "__pycache__"}


def installed_path():
    kpackagetool = shutil.which("kpackagetool6")
    if not kpackagetool:
        raise RuntimeError("kpackagetool6 not found")

    proc = subprocess.run(
        [kpackagetool, "-t", "Plasma/Applet", "-s", PLUGIN_ID],
        text=True,
        capture_output=True,
        timeout=30,
    )
    if proc.returncode != 0:
        raise RuntimeError(
            "kpackagetool6 could not resolve the installed package: "
            + (proc.stderr.strip() or proc.stdout.strip())
        )

    for line in proc.stdout.splitlines():
        match = re.match(r"\s*Path\s*:\s*(.+?)/?\s*$", line)
        if match:
            return pathlib.Path(match.group(1))

    data_home = pathlib.Path(
        os.environ.get("XDG_DATA_HOME", pathlib.Path.home() / ".local/share")
    )
    candidate = data_home / "plasma/plasmoids" / PLUGIN_ID
    if candidate.is_dir():
        return candidate
    raise RuntimeError("installed package path not found in kpackagetool6 output")


def file_hashes(root):
    hashes = {}
    for path in sorted(root.rglob("*")):
        if not path.is_file():
            continue
        rel = path.relative_to(root)
        if any(part in IGNORED for part in rel.parts):
            continue
        hashes[str(rel)] = hashlib.sha256(path.read_bytes()).hexdigest()
    return hashes


def main():
    try:
        installed = installed_path()
    except Exception as exc:
        print(f"FAIL: {exc}")
        return 1

    print(f"source:    {ROOT}")
    print(f"installed: {installed}")
    if not installed.is_dir():
        print("FAIL: installed package directory does not exist")
        return 1

    translation = installed / "contents/locale/de/LC_MESSAGES" / f"plasma_applet_{PLUGIN_ID}.mo"
    if not translation.is_file():
        print(f"FAIL: installed German translation not found: {translation.relative_to(installed)}")
        return 1

    source = file_hashes(ROOT)
    package = file_hashes(installed)

    missing = sorted(set(source) - set(package))
    extra = sorted(set(package) - set(source))
    changed = sorted(
        name for name in set(source) & set(package)
        if source[name] != package[name]
    )

    for name in missing:
        print(f"MISSING in installed package: {name}")
    for name in extra:
        print(f"EXTRA in installed package: {name}")
    for name in changed:
        print(f"DIFFERS: {name}")

    if missing or extra or changed:
        print(
            f"FAIL: {len(missing)} missing, {len(extra)} extra, "
            f"{len(changed)} differing file(s)"
        )
        print("Run ./install.sh to refresh the installed plasmoid.")
        return 1

    print(f"PASS: installed package matches source ({len(source)} files)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
