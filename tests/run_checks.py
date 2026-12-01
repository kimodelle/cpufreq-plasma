#!/usr/bin/env python3
"""Run the cpufreqctl regression tests and validate the whole plasmoid."""

import json
import os
import pathlib
import shlex
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

ROOT = pathlib.Path(__file__).resolve().parents[1]
HELPER = ROOT / "contents/bin/cpufreqctl"
QML_IMPORT_PATH = "/usr/lib/qt6/qml"
EXPECTED_ID = "io.github.cpufreq.plasma"

PLAN_QML = [
    ROOT / "contents/config/config.qml",
    ROOT / "contents/ui/main.qml",
    ROOT / "contents/ui/CompactRepresentation.qml",
    ROOT / "contents/ui/FullRepresentation.qml",
    ROOT / "contents/ui/CoreBar.qml",
]

failures = []


def relative(path):
    try:
        return str(path.relative_to(ROOT))
    except ValueError:
        return str(path)


def run(label, command, *, env=None, timeout=180):
    print(f"\n== {label} ==")
    print("$ " + " ".join(shlex.quote(str(part)) for part in command))
    try:
        proc = subprocess.run(
            [str(part) for part in command],
            cwd=ROOT,
            env=env,
            text=True,
            capture_output=True,
            timeout=timeout,
        )
    except Exception as exc:  # missing binary, timeout, etc.
        print(f"FAILED TO RUN: {exc}")
        failures.append(label)
        return None

    if proc.stdout.strip():
        print(proc.stdout.rstrip())
    if proc.stderr.strip():
        print(proc.stderr.rstrip())
    print(f"exit={proc.returncode}")
    if proc.returncode != 0:
        failures.append(label)
    return proc


def parse_configs():
    print("\n== JSON/XML parsing ==")
    wanted = [ROOT / "metadata.json", ROOT / "contents/config/main.xml"]
    for path in wanted:
        if not path.is_file():
            print(f"MISSING: {relative(path)}")
            failures.append("required config exists")

    for path in sorted(ROOT.rglob("*")):
        if not path.is_file() or ".freebuff" in path.parts:
            continue
        if path.suffix == ".json":
            try:
                with path.open() as handle:
                    json.load(handle)
                print(f"parsed JSON: {relative(path)}")
            except Exception as exc:
                print(f"FAILED JSON {relative(path)}: {exc}")
                failures.append("JSON parsing")
        elif path.suffix in (".xml", ".policy"):
            try:
                ET.parse(path)
                kind = "XML" if path.suffix == ".xml" else "policy XML"
                print(f"parsed {kind}: {relative(path)}")
            except Exception as exc:
                print(f"FAILED XML {relative(path)}: {exc}")
                failures.append("XML parsing")


def lint_qml():
    print("\n== QML files ==")
    for path in PLAN_QML:
        if path.is_file():
            print(f"present: {relative(path)}")
        else:
            print(f"MISSING: {relative(path)}")
            failures.append("plan QML exists")

    qml_files = sorted(ROOT.glob("contents/**/*.qml"))
    extras = [path for path in qml_files if path not in PLAN_QML]
    for path in extras:
        print(f"also present: {relative(path)}")

    qmllint = shutil.which("qmllint")
    if not qmllint:
        print("qmllint not found")
        failures.append("qmllint available")
        return
    if not pathlib.Path(QML_IMPORT_PATH).is_dir():
        print(f"QML import path not found: {QML_IMPORT_PATH}")
        failures.append("QML import path")
        return

    proc = run(
        f"qmllint ({len(qml_files)} files)",
        [qmllint, "-I", QML_IMPORT_PATH, *qml_files],
        timeout=120,
    )
    if proc is not None and proc.returncode == 0:
        print(f"clean: {len(qml_files)} QML files")


def check_syntax():
    node = shutil.which("node")
    if node:
        run("JavaScript syntax", [node, "--check", "contents/ui/cpufreq.js"])
    else:
        print("\n== JavaScript syntax ==")
        print("node not found; cannot run node --check")
        failures.append("node available")

    run("helper shell syntax", ["bash", "-n", "contents/bin/cpufreqctl"])
    run("installer shell syntax", ["bash", "-n", "install.sh"])
    run("bundled system installer shell syntax", ["bash", "-n", "contents/bin/install-system.sh"])


def run_regression_tests():
    run(
        "cpufreqctl regression tests",
        [sys.executable, "tests/test_cpufreqctl.py", "-v"],
        timeout=120,
    )
    run(
        "translation catalog",
        [sys.executable, "tests/test_translations.py"],
        timeout=60,
    )


def install_into_throwaway_root():
    kpackagetool = shutil.which("kpackagetool6")
    if not kpackagetool:
        print("\n== isolated kpackagetool6 install ==")
        print("kpackagetool6 not found")
        failures.append("kpackagetool6 available")
        return

    with tempfile.TemporaryDirectory(prefix="cpufreq-kpackage-") as tmp:
        env = os.environ.copy()
        env["XDG_DATA_HOME"] = tmp
        proc = run(
            "isolated kpackagetool6 install",
            [kpackagetool, "-t", "Plasma/Applet", "-i", str(ROOT)],
            env=env,
            timeout=120,
        )
        if proc is None or proc.returncode != 0:
            return

        installed = pathlib.Path(tmp) / "plasma/plasmoids" / EXPECTED_ID
        metadata = installed / "metadata.json"
        print(f"throwaway target: {tmp}")
        print(f"installed package: {installed}")
        if not metadata.is_file():
            print("FAILED: installed package metadata.json not found")
            failures.append("throwaway install contents")
            return
        translation = installed / "contents/locale/de/LC_MESSAGES" / f"plasma_applet_{EXPECTED_ID}.mo"
        if not translation.is_file():
            print(f"FAILED: installed translation catalog not found: {relative(translation)}")
            failures.append("throwaway install translation")
        try:
            data = json.loads(metadata.read_text())
            plugin_id = data.get("KPlugin", {}).get("Id")
            print(f"installed plugin id: {plugin_id}")
            if plugin_id != EXPECTED_ID:
                failures.append("installed plugin id")
        except Exception as exc:
            print(f"FAILED to parse installed metadata: {exc}")
            failures.append("installed metadata parse")


def cpu_state():
    proc = subprocess.run(
        ["bash", str(HELPER), "--json"],
        cwd=ROOT,
        text=True,
        capture_output=True,
        timeout=30,
    )
    if proc.returncode != 0:
        raise RuntimeError(proc.stderr.strip() or proc.stdout.strip())
    data = json.loads(proc.stdout)
    return {
        "governor": data.get("governor"),
        "governorMixed": data.get("governorMixed"),
        "minFreq": data.get("limits", {}).get("min"),
        "maxFreq": data.get("limits", {}).get("max"),
        "boostEnabled": data.get("boost", {}).get("enabled"),
        "online": [core.get("online") for core in data.get("cores", [])],
    }


def main():
    before = None
    print("== CPU state before ==")
    try:
        before = cpu_state()
        print(json.dumps(before, sort_keys=True))
    except Exception as exc:
        print(f"FAILED to read CPU state: {exc}")
        failures.append("CPU state before")

    run_regression_tests()
    parse_configs()
    lint_qml()
    check_syntax()
    install_into_throwaway_root()

    print("\n== CPU state after ==")
    after = None
    try:
        after = cpu_state()
        print(json.dumps(after, sort_keys=True))
    except Exception as exc:
        print(f"FAILED to read CPU state: {exc}")
        failures.append("CPU state after")

    if before is not None and after is not None:
        stable = (
            before["governor"] == after["governor"]
            and before["governorMixed"] == after["governorMixed"]
            and before["minFreq"] == after["minFreq"]
            and before["maxFreq"] == after["maxFreq"]
            and before["boostEnabled"] == after["boostEnabled"]
            # Some systems hotplug/online extra CPUs on their own. Require
            # every core that was online at the start to stay online, while
            # allowing an externally onlined core to appear.
            and all(not was_online or is_online
                    for was_online, is_online in zip(before["online"], after["online"]))
        )
        if stable:
            print("CPU state unchanged (governor, configured min/max, boost; online cores stayed online)")
            if before["online"] != after["online"]:
                print("note: extra cores were brought online by the system during the test")
        else:
            print("CPU STATE CHANGED")
            print("before:", json.dumps(before, sort_keys=True))
            print("after: ", json.dumps(after, sort_keys=True))
            failures.append("CPU state changed")

    print("\n== RESULT ==")
    if failures:
        print("FAIL: " + ", ".join(failures))
        return 1
    print("PASS: regression tests and project validation completed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
