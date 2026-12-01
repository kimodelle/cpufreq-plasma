#!/usr/bin/env python3
"""Probe the validation harness with deliberate failures on a disposable copy.

The real project tree is never modified. Each probe runs in a temporary copy,
asserts a nonzero exit and the expected failing check, and verifies that the
original tree's file hashes are unchanged at the end.
"""

import hashlib
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
IGNORED = {".freebuff", ".git", "dist", "__pycache__"}

failures = []


def manifest(root):
    entries = []
    for path in sorted(root.rglob("*")):
        if not path.is_file():
            continue
        rel = path.relative_to(root)
        if any(part in IGNORED for part in rel.parts):
            continue
        entries.append((str(rel), hashlib.sha256(path.read_bytes()).hexdigest()))
    return entries


def run(command, cwd):
    env = os.environ.copy()
    env.pop("MAKEFLAGS", None)
    env.pop("MFLAGS", None)
    return subprocess.run(
        [str(part) for part in command],
        cwd=cwd,
        env=env,
        text=True,
        capture_output=True,
        timeout=180,
    )


def show(label, proc):
    output = proc.stdout + proc.stderr
    print(f"\n== {label} ==")
    print("$ " + " ".join(str(part) for part in proc.args))
    print(f"exit={proc.returncode}")
    for line in output.splitlines():
        if any(marker in line for marker in (
            "Syntax error", "FAIL:", "FAILED", "AssertionError",
            "Successfully installed", "PASS:",
        )):
            print(line)


def expect_failure(label, proc, needles):
    output = proc.stdout + proc.stderr
    ok = proc.returncode != 0
    print(f"{label}: exit={proc.returncode}, expected non-zero: {'OK' if ok else 'FAIL'}")
    if not ok:
        failures.append(f"{label} exit")
    for needle in needles:
        if needle not in output:
            print(f"{label}: missing expected output: {needle!r}")
            failures.append(f"{label} output")
    if "PASS:" in output:
        print(f"{label}: harness reported PASS despite the injected failure")
        failures.append(f"{label} false PASS")
    if not ok:
        print(f"\n--- {label} full output ---\n{output}")


def main():
    make = shutil.which("make")
    if not make:
        print("SELF-TEST FAIL: make not found")
        return 1

    before = manifest(ROOT)
    print(f"original tree: {len(before)} files")

    with tempfile.TemporaryDirectory(prefix="cpufreq-selftest-") as tmp:
        copy = pathlib.Path(tmp) / "project"
        shutil.copytree(
            ROOT,
            copy,
            ignore=shutil.ignore_patterns(*IGNORED),
        )

        # Derive the count the same way run_checks.py does, so adding a QML
        # file does not break this expectation.
        qml_count = len(sorted(copy.glob("contents/**/*.qml")))
        qml = copy / "contents/ui/CoreBar.qml"
        original_qml = ROOT / "contents/ui/CoreBar.qml"
        qml.write_text(qml.read_text() + "\nselftest_invalid_qml !!!\n")
        try:
            proc = run([make, "-C", str(copy), "test"], cwd=copy)
            show("QML failure through make test", proc)
            expect_failure(
                "QML failure",
                proc,
                [f"FAIL: qmllint ({qml_count} files)", "Syntax error"],
            )
        except Exception as exc:
            print(f"QML probe could not complete: {exc}")
            failures.append("QML probe")
        finally:
            shutil.copy2(original_qml, qml)

        regression = copy / "tests/test_cpufreqctl.py"
        original_regression = ROOT / "tests/test_cpufreqctl.py"
        source = regression.read_text()
        old = '        self.assertFalse(state["governorMixed"])\n'
        new = '        self.assertTrue(state["governorMixed"])\n'
        if source.count(old) != 1:
            print("regression probe: expected assertion occurrence not found")
            failures.append("regression probe setup")
        else:
            regression.write_text(source.replace(old, new, 1))
            try:
                proc = run(["bash", str(copy / "tests/run.sh")], cwd=copy)
                show("Regression failure through tests/run.sh", proc)
                expect_failure(
                    "Regression failure",
                    proc,
                    [
                        "FAIL: test_offline_core_does_not_create_mixed_governor",
                        "FAILED (failures=1)",
                        "FAIL: cpufreqctl regression tests",
                    ],
                )
            except Exception as exc:
                print(f"regression probe could not complete: {exc}")
                failures.append("regression probe")
            finally:
                shutil.copy2(original_regression, regression)

    after = manifest(ROOT)
    if before == after:
        print(f"\noriginal tree unchanged: {len(after)} files")
    else:
        print("\nORIGINAL TREE CHANGED DURING SELF-TEST")
        failures.append("original tree changed")

    print("\n== SELF-TEST RESULT ==")
    if failures:
        print("FAIL: " + ", ".join(failures))
        return 1
    print("PASS: both injected failures propagated and the original tree is unchanged")
    return 0


if __name__ == "__main__":
    sys.exit(main())
