#!/usr/bin/env python3
"""Verify the release artifacts, including the plasmoid and system installer."""

import hashlib
import json
import os
import pathlib
import re
import shutil
import stat
import subprocess
import sys
import tarfile
import tempfile
import xml.etree.ElementTree as ET
import zipfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
PLUGIN_ID = "io.github.cpufreq.plasma"
HELPER_LOGICAL = "/usr/local/libexec/cpufreq-widget/cpufreqctl"
POLICY_LOGICAL = "/usr/share/polkit-1/actions/io.github.kde.plasma.cpufreq.policy"
ACTION_ID = "org.kde.plasma.cpufreq.set"


def fail(message):
    print(f"FAIL: {message}")
    return False


def run(command, **kwargs):
    proc = subprocess.run(
        [str(part) for part in command],
        text=True,
        capture_output=True,
        **kwargs,
    )
    if proc.stdout.strip():
        print(proc.stdout.rstrip())
    if proc.stderr.strip():
        print(proc.stderr.rstrip())
    print(f"exit={proc.returncode}")
    return proc


def verify_checksum(archive):
    checksum_file = archive.with_name(archive.name + ".sha256")
    if not checksum_file.is_file():
        return fail(f"checksum not found: {checksum_file.name}")
    expected = checksum_file.read_text().split()[0]
    actual = hashlib.sha256(archive.read_bytes()).hexdigest()
    if expected != actual:
        return fail(f"checksum mismatch: {archive.name}")
    print(f"checksum OK: {archive.name}")
    return True


def extract_tar(archive, destination):
    with tarfile.open(archive, "r:gz") as tar:
        try:
            tar.extractall(destination, filter="data")
        except TypeError:
            tar.extractall(destination)
    return pathlib.Path(destination)


def verify_source_archive(archive, version):
    if not verify_checksum(archive):
        return False
    with tempfile.TemporaryDirectory(prefix="cpufreq-source-") as tmp:
        extract_tar(archive, tmp)
        project = pathlib.Path(tmp) / f"cpufreq-plasma-{version}"
        if not project.is_dir():
            return fail("source archive has no expected top-level directory")
        if not (project / "metadata.json").is_file():
            return fail("source archive has no metadata.json")
        if not (project / "contents/bin/install-system.sh").is_file():
            return fail("source archive has no bundled system installer")
        proc = run(["make", "test"], cwd=project, timeout=180)
        if proc.returncode != 0:
            return fail("extracted source archive failed make test")
    print("PASS: source archive checksum and extracted tests")
    return True


def verify_plasmoid_archive(archive):
    if not verify_checksum(archive):
        return False
    with zipfile.ZipFile(archive, "r") as zf:
        names = set(zf.namelist())
        expected = {"metadata.json"}
        for path in (ROOT / "contents").rglob("*"):
            if path.is_file():
                expected.add(path.relative_to(ROOT).as_posix())
        if names != expected:
            missing = sorted(expected - names)
            extra = sorted(names - expected)
            return fail(f"plasmoid members differ; missing={missing} extra={extra}")
        if any(name != "metadata.json" and not name.startswith("contents/")
               for name in names):
            return fail("plasmoid has entries outside metadata.json and contents/")
        for executable in ("contents/bin/cpufreqctl", "contents/bin/install-system.sh"):
            info = zf.getinfo(executable)
            if not (info.external_attr >> 16) & stat.S_IXUSR:
                return fail(f"plasmoid lost executable bit: {executable}")
        data = json.loads(zf.read("metadata.json"))
        if data.get("KPackageStructure") != "Plasma/Applet":
            return fail("plasmoid metadata is not a Plasma/Applet package")
        if data.get("KPlugin", {}).get("Id") != PLUGIN_ID:
            return fail("plasmoid metadata has the wrong Id")
    print("PASS: plasmoid archive root, contents and executable bits")

    kpackagetool = shutil.which("kpackagetool6")
    if not kpackagetool:
        return fail("kpackagetool6 not found")
    with tempfile.TemporaryDirectory(prefix="cpufreq-plasmoid-install-") as tmp:
        packageroot = pathlib.Path(tmp) / "packageroot"
        packageroot.mkdir()
        proc = run([
            kpackagetool, "-t", "Plasma/Applet", "-p", str(packageroot),
            "-i", str(archive),
        ], timeout=120)
        if proc.returncode != 0:
            return fail("kpackagetool6 rejected the .plasmoid")
        main_files = list(packageroot.rglob("contents/ui/main.qml"))
        if len(main_files) != 1:
            return fail("installed plasmoid has no unique contents/ui/main.qml")
        installed = main_files[0].parents[2]
        if not (installed / "metadata.json").is_file():
            return fail("installed plasmoid has no metadata.json")
        for executable in ("contents/bin/cpufreqctl", "contents/bin/install-system.sh"):
            path = installed / executable
            if not path.is_file() or not os.access(path, os.X_OK):
                return fail(f"installed plasmoid helper is not executable: {executable}")
        print(f"PASS: kpackagetool6 installed .plasmoid at {installed}")
    return True


def parse_policy(path):
    tree = ET.parse(path)
    root = tree.getroot()
    action = root.find("action")
    if action is None:
        raise RuntimeError("policy has no action")
    action_id = action.get("id")
    annotation = action.find(
        "annotate[@key='org.freedesktop.policykit.exec.path']"
    )
    if annotation is None:
        raise RuntimeError("policy has no exec.path annotation")
    return action_id, (annotation.text or "").strip()


def helper_state(path):
    proc = subprocess.run(
        ["bash", str(path), "--json"],
        text=True,
        capture_output=True,
        timeout=30,
    )
    if proc.returncode != 0:
        raise RuntimeError(proc.stderr.strip() or proc.stdout.strip())
    return json.loads(proc.stdout)


def verify_helper_detection(archive, version):
    """Prove read-only/full-control detection and the apply routing branch."""
    with tempfile.TemporaryDirectory(prefix="cpufreq-helper-detect-") as tmp:
        work = pathlib.Path(tmp)
        extract_tar(archive, work / "source")
        project = work / "source" / f"cpufreq-plasma-{version}"
        packaged = project / "contents/bin/cpufreqctl"

        empty_local = work / "empty-local"
        empty_policy = work / "empty-policy"
        empty_local.mkdir()
        empty_policy.mkdir()
        before = helper_state_in_sandbox(packaged, empty_local, empty_policy, uid=1000)
        if before.get("helper", {}).get("ready") is not False:
            return fail("helper did not report read-only before system install")
        print("PASS: helper reports read-only before system install")

        missing = run_apply_in_sandbox(packaged, empty_local, empty_policy, uid=1000)
        if missing.returncode != 3 or '"helper-missing"' not in missing.stdout:
            return fail("helper did not report helper-missing without system files")
        print("PASS: helper reports helper-missing without system files")

        stage_local = work / "stage-local"
        stage_policy = work / "stage-policy"
        stage_local.mkdir()
        stage_policy.mkdir()
        install = run_system_install(project, stage_local, stage_policy)
        if install.returncode != 0:
            return fail("bundled system installation failed in the sandbox")
        installed_helper = stage_local / "libexec/cpufreq-widget/cpufreqctl"
        installed_policy = stage_policy / "io.github.kde.plasma.cpufreq.policy"
        if not installed_helper.is_file() or not os.access(installed_helper, os.X_OK):
            return fail("installed system helper is missing or not executable")
        if not installed_policy.is_file():
            return fail("installed polkit action is missing")
        action_id, exec_path = parse_policy(installed_policy)
        if action_id != ACTION_ID or exec_path != HELPER_LOGICAL:
            return fail("installed policy action id or exec.path is wrong")
        print("PASS: system files installed at the policy's exact paths")

        after = helper_state_in_sandbox(
            packaged, stage_local, stage_policy, uid=1000
        )
        if after.get("helper", {}).get("ready") is not True:
            return fail("helper did not report full control after system install")
        print("PASS: helper reports full control after system install")

        fake = work / "fake-pkexec"
        fake.mkdir()
        target_record = work / "pkexec-target"
        (fake / "pkexec").write_text(
            "#!/bin/sh\n"
            f"printf '%s\\n' \"${{1-}}\" > {target_record}\n"
            "printf '%s\\n' '{\"ok\":true,\"dryRun\":true,\"message\":\"fake\",\"operations\":[],\"errors\":[]}'\n"
        )
        (fake / "pkexec").chmod(0o755)
        routed = run_apply_in_sandbox(
            packaged, stage_local, stage_policy, uid=1000,
            extra_paths=[fake],
        )
        if routed.returncode != 0 or '"ok":true' not in routed.stdout:
            return fail("helper did not route an apply through the installed system path")
        if target_record.read_text().strip() != HELPER_LOGICAL:
            return fail("helper passed the wrong path to pkexec")
        print("PASS: helper routes apply through pkexec to the system helper")
    return True


def bwrap_base(local, policy, uid=0):
    return [
        "bwrap",
        "--unshare-user", "--uid", str(uid), "--gid", str(uid),
        "--dev-bind", "/", "/",
        "--bind", str(local), "/usr/local",
        "--bind", str(policy), "/usr/share/polkit-1/actions",
    ]


def run_system_install(project, local, policy):
    return subprocess.run(
        bwrap_base(local, policy) + ["/bin/bash", str(project / "install.sh"), "--system"],
        text=True,
        capture_output=True,
        timeout=60,
    )


def helper_state_in_sandbox(helper, local, policy, uid):
    command = bwrap_base(local, policy, uid) + [
        "/bin/bash", str(helper), "--json",
    ]
    proc = subprocess.run(command, text=True, capture_output=True, timeout=30)
    if proc.returncode != 0:
        raise RuntimeError(proc.stderr.strip() or proc.stdout.strip())
    return json.loads(proc.stdout)


def run_apply_in_sandbox(helper, local, policy, uid, extra_paths=None):
    command = bwrap_base(local, policy, uid)
    env = os.environ.copy()
    if extra_paths:
        env["PATH"] = os.pathsep.join(str(path) for path in extra_paths) + os.pathsep + env.get("PATH", "")
    return subprocess.run(
        command + ["/bin/bash", str(helper), "--apply", "--boost=0"],
        text=True,
        capture_output=True,
        timeout=30,
        env=env,
    )


def verify_system_archive(archive, version):
    if not verify_checksum(archive):
        return False
    with tempfile.TemporaryDirectory(prefix="cpufreq-system-") as tmp:
        work = pathlib.Path(tmp)
        extract_tar(archive, work)
        project = work / f"cpufreq-plasma-{version}-system"
        if not (project / "install.sh").is_file():
            return fail("system archive has no install.sh")
        if not (project / "contents/bin/install-system.sh").is_file():
            return fail("system archive has no bundled installer")
        for name in ("cpufreqctl", "org.kde.plasma.cpufreq.policy"):
            if not (project / "contents/bin" / name).is_file():
                return fail(f"system archive is missing {name}")

        if os.geteuid() != 0:
            nonroot = subprocess.run(
                ["/bin/bash", str(project / "install.sh"), "--system"],
                text=True, capture_output=True, timeout=30,
            )
            if nonroot.returncode == 0 or "requires administrator" not in (nonroot.stdout + nonroot.stderr):
                return fail("system install did not fail closed as a non-root user")
            bundled_nonroot = subprocess.run(
                ["/bin/bash", str(project / "contents/bin/install-system.sh")],
                text=True, capture_output=True, timeout=30,
            )
            if bundled_nonroot.returncode == 0 or "requires administrator" not in (bundled_nonroot.stdout + bundled_nonroot.stderr):
                return fail("bundled installer did not fail closed as a non-root user")
            print("PASS: non-root system install fails closed with a clear message")

        local = work / "stage-local"
        policy = work / "stage-policy"
        local.mkdir()
        policy.mkdir()
        first = run_system_install(project, local, policy)
        if first.returncode != 0:
            return fail("system archive install failed")
        installed_helper = local / "libexec/cpufreq-widget/cpufreqctl"
        installed_policy = policy / "io.github.kde.plasma.cpufreq.policy"
        if not installed_helper.is_file() or not installed_policy.is_file():
            return fail("system archive did not install both expected files")
        inspect = subprocess.run(
            bwrap_base(local, policy) + [
                "/bin/sh", "-c",
                "stat -c '%a %U:%G' /usr/local/libexec/cpufreq-widget/cpufreqctl "
                "/usr/share/polkit-1/actions/io.github.kde.plasma.cpufreq.policy",
            ],
            text=True, capture_output=True, timeout=30,
        )
        modes = [line.strip() for line in inspect.stdout.splitlines() if line.strip()]
        if inspect.returncode != 0 or modes != ["755 root:root", "644 root:root"]:
            print(inspect.stdout)
            print(inspect.stderr)
            return fail(f"system file modes/ownership wrong: {modes}")
        print("PASS: system files have 0755/0644 root:root ownership")
        second = run_system_install(project, local, policy)
        if second.returncode != 0:
            return fail("re-running system install failed (not idempotent)")
        print("PASS: system archive install is idempotent")

        uninstall = subprocess.run(
            bwrap_base(local, policy) + ["/bin/bash", str(project / "install.sh"), "--uninstall-system"],
            text=True, capture_output=True, timeout=30,
        )
        if uninstall.returncode != 0:
            return fail("system uninstall failed")
        if installed_helper.exists() or installed_policy.exists():
            return fail("system uninstall left files behind")
        repeat = subprocess.run(
            bwrap_base(local, policy) + ["/bin/bash", str(project / "install.sh"), "--uninstall-system"],
            text=True, capture_output=True, timeout=30,
        )
        if repeat.returncode != 0:
            return fail("repeated system uninstall failed")
        print("PASS: system uninstall is idempotent")

        extra = subprocess.run(
            ["/bin/bash", str(project / "contents/bin/install-system.sh"), "unexpected"],
            text=True, capture_output=True, timeout=30,
        )
        if extra.returncode == 0 or "takes no arguments" not in (extra.stdout + extra.stderr):
            return fail("bundled installer accepted unexpected arguments")
        print("PASS: bundled installer refuses unexpected arguments")
    return True


def verify_user_install(archive, version):
    kpackagetool = shutil.which("kpackagetool6")
    if not kpackagetool:
        return fail("kpackagetool6 not found for install.sh test")
    with tempfile.TemporaryDirectory(prefix="cpufreq-user-install-") as tmp:
        work = pathlib.Path(tmp)
        extract_tar(archive, work)
        project = work / f"cpufreq-plasma-{version}"
        env = os.environ.copy()
        env["XDG_DATA_HOME"] = str(work / "data")
        for attempt in ("first", "second"):
            proc = subprocess.run(
                ["bash", str(project / "install.sh")],
                cwd=project, env=env, text=True, capture_output=True, timeout=120,
            )
            if proc.returncode != 0:
                print(proc.stdout)
                print(proc.stderr)
                return fail(f"default install failed on {attempt} run")
        installed = work / "data/plasma/plasmoids" / PLUGIN_ID
        if not (installed / "contents/ui/main.qml").is_file():
            return fail("install.sh default mode did not install the applet")
        print("PASS: install.sh default mode is idempotent and installs the applet")
    return True


def main():
    metadata = json.loads((ROOT / "metadata.json").read_text())
    version = metadata.get("KPlugin", {}).get("Version", "0.0.0")
    source = ROOT / "dist" / f"cpufreq-plasma-{version}.tar.gz"
    plasmoid = ROOT / "dist" / f"cpufreq-plasma-{version}.plasmoid"
    system = ROOT / "dist" / f"cpufreq-plasma-{version}-system.tar.gz"
    for artifact in (source, plasmoid, system):
        if not artifact.is_file():
            return 1 if fail(f"artifact missing: {artifact.relative_to(ROOT)}") else 1

    if not verify_source_archive(source, version):
        return 1
    if not verify_plasmoid_archive(plasmoid):
        return 1
    if not verify_system_archive(system, version):
        return 1
    if not verify_user_install(source, version):
        return 1
    if not verify_helper_detection(source, version):
        return 1
    print("PASS: all release artifacts, installation paths and helper detection verified")
    return 0


if __name__ == "__main__":
    sys.exit(main())
