#!/usr/bin/env python3
"""Build the release artifacts without external packaging dependencies."""

import hashlib
import json
import pathlib
import sys
import tarfile
import stat
import zipfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
DIST = ROOT / "dist"
EXCLUDED = {".freebuff", ".git", "dist", "__pycache__"}
PLUGIN_ID = "io.github.cpufreq.plasma"
SOURCE_METADATA = "metadata.json"
PACKAGE_CONTENTS = "contents"
HELPER = "contents/bin/cpufreqctl"
SYSTEM_INSTALLER = "contents/bin/install-system.sh"
POLICY = "contents/bin/org.kde.plasma.cpufreq.policy"


def metadata():
    return json.loads((ROOT / SOURCE_METADATA).read_text())


def source_files():
    files = []
    for path in sorted(ROOT.rglob("*")):
        if not path.is_file():
            continue
        rel = path.relative_to(ROOT)
        if any(part in EXCLUDED for part in rel.parts):
            continue
        files.append((path, rel))
    return files


def plasmoid_files():
    contents = ROOT / PACKAGE_CONTENTS
    if not contents.is_dir():
        raise RuntimeError("contents/ is missing")
    files = []
    for path in sorted(contents.rglob("*")):
        if path.is_file():
            files.append((path, path.relative_to(ROOT)))
    files.append((ROOT / SOURCE_METADATA, pathlib.Path(SOURCE_METADATA)))
    return files


def write_checksum(path):
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    checksum = path.with_name(path.name + ".sha256")
    checksum.write_text(f"{digest}  {path.name}\n")
    return digest


def build_source(prefix):
    archive = DIST / f"{prefix}.tar.gz"
    files = source_files()
    if not files:
        raise RuntimeError("no files to package")

    with tarfile.open(archive, "w:gz") as tar:
        for path, rel in files:
            tar.add(path, arcname=f"{prefix}/{rel}", recursive=False)

    with tarfile.open(archive, "r:gz") as tar:
        members = set(tar.getnames())
    expected = {f"{prefix}/{rel}" for _, rel in files}
    if members != expected:
        raise RuntimeError("source archive contents do not match the source tree")
    return archive


def build_system_archive(prefix):
    archive = DIST / f"{prefix}-system.tar.gz"
    prefix_dir = f"{prefix}-system"
    files = [
        (ROOT / "install.sh", pathlib.Path("install.sh")),
        (ROOT / SYSTEM_INSTALLER, pathlib.Path(SYSTEM_INSTALLER)),
        (ROOT / HELPER, pathlib.Path(HELPER)),
        (ROOT / POLICY, pathlib.Path(POLICY)),
        (ROOT / "LICENSE", pathlib.Path("LICENSE")),
        (ROOT / "CREDITS", pathlib.Path("CREDITS")),
    ]
    for path, _ in files:
        if not path.is_file():
            raise RuntimeError(f"system archive source is missing: {path.relative_to(ROOT)}")
    with tarfile.open(archive, "w:gz") as tar:
        for path, rel in files:
            tar.add(path, arcname=f"{prefix_dir}/{rel}", recursive=False)
    with tarfile.open(archive, "r:gz") as tar:
        members = set(tar.getnames())
    expected = {f"{prefix_dir}/{rel}" for _, rel in files}
    if members != expected:
        raise RuntimeError("system archive contents do not match its file set")
    return archive


def build_plasmoid(prefix, version):
    data = metadata()
    if data.get("KPackageStructure") != "Plasma/Applet":
        raise RuntimeError("metadata.json does not declare Plasma/Applet")
    plugin = data.get("KPlugin", {})
    if plugin.get("Id") != PLUGIN_ID:
        raise RuntimeError(f"metadata.json Id is not {PLUGIN_ID}")
    if plugin.get("Version") != version:
        raise RuntimeError("metadata.json version changed while packaging")

    files = plasmoid_files()
    archive = DIST / f"{prefix}.plasmoid"
    expected = {rel.as_posix() for _, rel in files}
    if SOURCE_METADATA not in expected:
        raise RuntimeError("metadata.json is missing from the plasmoid")
    if not (ROOT / HELPER).is_file():
        raise RuntimeError("contents/bin/cpufreqctl is missing")

    for executable in (HELPER, SYSTEM_INSTALLER):
        mode = (ROOT / executable).stat().st_mode
        if not mode & stat.S_IXUSR:
            raise RuntimeError(f"{executable} is not executable in source")

    with zipfile.ZipFile(
        archive,
        "w",
        compression=zipfile.ZIP_DEFLATED,
        compresslevel=9,
    ) as zf:
        # Write metadata first, then all package contents. No wrapper directory.
        zf.write(ROOT / SOURCE_METADATA, SOURCE_METADATA)
        for path, rel in files:
            if rel.as_posix() == SOURCE_METADATA:
                continue
            zf.write(path, rel.as_posix())

    with zipfile.ZipFile(archive, "r") as zf:
        names = set(zf.namelist())
        if names != expected:
            missing = sorted(expected - names)
            extra = sorted(names - expected)
            raise RuntimeError(
                "plasmoid archive root/content mismatch"
                + (f"; missing={missing}" if missing else "")
                + (f"; extra={extra}" if extra else "")
            )
        if any(name != SOURCE_METADATA and not name.startswith("contents/")
               for name in names):
            raise RuntimeError("plasmoid archive has entries outside metadata.json and contents/")
        for executable in (HELPER, SYSTEM_INSTALLER):
            info = zf.getinfo(executable)
            mode = info.external_attr >> 16
            if not mode & stat.S_IXUSR:
                raise RuntimeError(f"plasmoid archive lost the executable bit for {executable}")
        packaged_metadata = json.loads(zf.read(SOURCE_METADATA))
        if packaged_metadata.get("KPlugin", {}).get("Id") != PLUGIN_ID:
            raise RuntimeError("plasmoid archive has the wrong plugin Id")
    return archive


def main(argv):
    data = metadata()
    version = data.get("KPlugin", {}).get("Version", "0.0.0")
    prefix = f"cpufreq-plasma-{version}"
    DIST.mkdir(exist_ok=True)

    if "--system-only" in argv:
        system = build_system_archive(prefix)
        system_digest = write_checksum(system)
        print(f"wrote {system.relative_to(ROOT)} ({system.stat().st_size} bytes)")
        print(f"wrote {system.with_name(system.name + '.sha256').relative_to(ROOT)}")
        print(f"sha256 {system_digest}")
        return 0

    if argv:
        raise RuntimeError(f"unknown option: {argv[0]}")

    source = build_source(prefix)
    plasmoid = build_plasmoid(prefix, version)
    system = build_system_archive(prefix)

    source_digest = write_checksum(source)
    plasmoid_digest = write_checksum(plasmoid)
    system_digest = write_checksum(system)
    print(f"wrote {source.relative_to(ROOT)} ({source.stat().st_size} bytes, {len(source_files())} files)")
    print(f"wrote {source.with_name(source.name + '.sha256').relative_to(ROOT)}")
    print(f"sha256 {source_digest}")
    print(f"wrote {plasmoid.relative_to(ROOT)} ({plasmoid.stat().st_size} bytes, {len(plasmoid_files())} files)")
    print(f"wrote {plasmoid.with_name(plasmoid.name + '.sha256').relative_to(ROOT)}")
    print(f"sha256 {plasmoid_digest}")
    print(f"wrote {system.relative_to(ROOT)} ({system.stat().st_size} bytes)")
    print(f"wrote {system.with_name(system.name + '.sha256').relative_to(ROOT)}")
    print(f"sha256 {system_digest}")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except (OSError, RuntimeError, ValueError, json.JSONDecodeError) as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        sys.exit(1)
