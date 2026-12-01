#!/usr/bin/env python3
"""Regression tests for cpufreqctl.

Every test runs a temporary copy of the helper against a temporary fake sysfs
tree. Only read mode and --dry-run apply mode are used, so these tests need no
root privileges, never call pkexec, and never change the host's CPU state.
"""

import json
import os
import pathlib
import shlex
import subprocess
import tempfile
import unittest

REPO_ROOT = pathlib.Path(__file__).resolve().parents[1]
HELPER_SOURCE = REPO_ROOT / "contents/bin/cpufreqctl"
REAL_FLROOT = 'FLROOT="/sys/devices/system/cpu"'
REAL_SYSTEM_HELPER = 'SYSTEM_HELPER="/usr/local/libexec/cpufreq-widget/cpufreqctl"'
REAL_POLICY_PATH = 'POLICY_PATH="/usr/share/polkit-1/actions/io.github.kde.plasma.cpufreq.policy"'
REAL_OPENRC_INITD = 'OPENRC_INITD="/etc/init.d"'
REAL_STATE_DIR = 'STATE_DIR="/var/lib/cpufreq-widget"'


class CpufreqctlFixture(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="cpufreqctl-test-")
        self.tmp = pathlib.Path(self._tmp.name)
        self.flroot = self.tmp / "sys"
        self.flroot.mkdir()
        self.bin = self.tmp / "bin"
        self.bin.mkdir()
        self.initd = self.tmp / "init.d"
        self.initd.mkdir()
        self.state_dir = self.tmp / "state"
        self.systemctl_log = self.tmp / "systemctl.log"
        self.openrc_log = self.tmp / "openrc.log"
        self.set_systemctl("disabled", 1)

        source = HELPER_SOURCE.read_text()
        self.assertIn(REAL_FLROOT, source)
        self.assertIn(REAL_SYSTEM_HELPER, source)
        self.assertIn(REAL_POLICY_PATH, source)
        self.assertIn(REAL_OPENRC_INITD, source)
        self.assertIn(REAL_STATE_DIR, source)
        source = source.replace(REAL_FLROOT, 'FLROOT="%s"' % self.flroot)
        source = source.replace(REAL_SYSTEM_HELPER, 'SYSTEM_HELPER="/nonexistent/cpufreqctl"')
        source = source.replace(REAL_POLICY_PATH, 'POLICY_PATH="/nonexistent/cpufreq-widget.policy"')
        source = source.replace(REAL_OPENRC_INITD, 'OPENRC_INITD="%s"' % self.initd)
        source = source.replace(REAL_STATE_DIR, 'STATE_DIR="%s"' % self.state_dir)

        self.helper = self.tmp / "cpufreqctl"
        self.helper.write_text(source)
        self.helper.chmod(0o755)

    def tearDown(self):
        self._tmp.cleanup()

    def _write(self, path, value):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(str(value))

    def set_systemctl(self, state, exit_code=0):
        script = self.bin / "systemctl"
        log = shlex.quote(str(self.systemctl_log))
        script.write_text(
            "#!/bin/sh\n"
            f"printf '%s\\n' \"$*\" >> {log}\n"
            "case \"$1\" in\n"
            f"  is-enabled) printf '%s\\n' {shlex.quote(state)}; exit {exit_code} ;;\n"
            "  *) exit 0 ;;\n"
            "esac\n"
        )
        script.chmod(0o755)

    def set_steamos_readonly(self, state, exit_code=0):
        script = self.bin / "steamos-readonly"
        script.write_text(
            "#!/bin/sh\n"
            f"printf '%s\\n' {shlex.quote(state)}\n"
            f"exit {exit_code}\n"
        )
        script.chmod(0o755)

    def set_openrc(self, enabled, running=True):
        (self.bin / "systemctl").unlink(missing_ok=True)
        init_script = self.initd / "irqbalance"
        init_script.write_text("#!/bin/sh\n")
        init_script.chmod(0o755)

        log = shlex.quote(str(self.openrc_log))
        show = '             irqbalance | default' if enabled else ''
        rc_update = self.bin / "rc-update"
        rc_update.write_text(
            "#!/bin/sh\n"
            f"printf 'rc-update %s\\n' \"$*\" >> {log}\n"
            "case \"$1\" in\n"
            f"  show) printf '%s\\n' {shlex.quote(show)}; exit 0 ;;\n"
            "  add|del) exit 0 ;;\n"
            "  *) exit 0 ;;\n"
            "esac\n"
        )
        rc_update.chmod(0o755)

        rc_service = self.bin / "rc-service"
        rc_service.write_text(
            "#!/bin/sh\n"
            f"printf 'rc-service %s\\n' \"$*\" >> {log}\n"
            "case \"$1 $2\" in\n"
            f"  'irqbalance status') exit {0 if running else 3} ;;\n"
            "  *) exit 0 ;;\n"
            "esac\n"
        )
        rc_service.chmod(0o755)

    def add_core(self, core_id, governor=None, online=None,
                 min_freq=1200000, max_freq=2000000, cpuinfo_max=2700000):
        """Add one fake CPU. A missing governor represents an offline core."""
        base = self.flroot / f"cpu{core_id}"
        base.mkdir(parents=True, exist_ok=True)
        if online is not None:
            self._write(base / "online", "1" if online else "0")
        if governor is None:
            return
        cpufreq = base / "cpufreq"
        self._write(cpufreq / "scaling_governor", governor)
        self._write(cpufreq / "scaling_min_freq", min_freq)
        self._write(cpufreq / "scaling_max_freq", max_freq)
        self._write(cpufreq / "cpuinfo_min_freq", min_freq)
        self._write(cpufreq / "cpuinfo_max_freq", cpuinfo_max)
        self._write(cpufreq / "scaling_available_frequencies", "")
        if core_id == 0:
            self._write(cpufreq / "scaling_available_governors",
                        "schedutil powersave performance")

    def set_no_turbo(self, value):
        self._write(self.flroot / "intel_pstate/no_turbo", value)

    def run_helper(self, *args, env_extra=None):
        env = os.environ.copy()
        env["PATH"] = str(self.bin) + os.pathsep + env.get("PATH", "")
        if env_extra:
            env.update(env_extra)
        proc = subprocess.run(
            ["bash", str(self.helper), *args],
            text=True,
            capture_output=True,
            env=env,
        )
        try:
            payload = json.loads(proc.stdout)
        except json.JSONDecodeError:
            self.fail(f"helper did not return JSON: stdout={proc.stdout!r} stderr={proc.stderr!r}")
        return payload, proc.returncode

    def mixed_messages(self, state):
        return [message for message in state["status"]["messages"]
                if "mixed" in message.lower()]

    def test_offline_core_does_not_create_mixed_governor(self):
        self.add_core(0, "schedutil", cpuinfo_max=3500000)
        self.add_core(1, None, online=False)

        state, status = self.run_helper("--json")

        self.assertEqual(status, 0)
        self.assertEqual(state["governor"], "schedutil")
        self.assertFalse(state["governorMixed"])
        self.assertEqual(self.mixed_messages(state), [])
        self.assertFalse(state["cores"][1]["online"])

    def test_online_mixed_governors_are_detected(self):
        self.add_core(0, "schedutil", cpuinfo_max=3500000)
        self.add_core(1, "powersave", online=True, cpuinfo_max=3500000)

        state, status = self.run_helper("--json")

        self.assertEqual(status, 0)
        self.assertEqual(state["governor"], "mixed")
        self.assertTrue(state["governorMixed"])
        self.assertEqual(len(self.mixed_messages(state)), 1)

    def test_offline_core_does_not_hide_real_mixed_governors(self):
        self.add_core(0, "schedutil", cpuinfo_max=3500000)
        self.add_core(1, None, online=False)
        self.add_core(2, "powersave", online=True, cpuinfo_max=3500000)

        state, status = self.run_helper("--json")

        self.assertEqual(status, 0)
        self.assertEqual(state["governor"], "mixed")
        self.assertTrue(state["governorMixed"])

    def test_helper_missing_detection_and_read_only_state(self):
        self.add_core(0, "schedutil")

        state, status = self.run_helper("--json")
        self.assertEqual(status, 0)
        self.assertFalse(state["helper"]["ready"])
        self.assertFalse(state["helper"]["installed"])
        self.assertFalse(state["helper"]["policyInstalled"])

        result, status = self.run_helper("--apply", "--boost=0")
        self.assertEqual(status, 3)
        self.assertEqual(result["error"], "helper-missing")

    def test_combined_boost_and_turbo_max_restore_succeeds(self):
        self.add_core(0, "schedutil", max_freq=2000000, cpuinfo_max=2700000)
        self.set_no_turbo(1)

        result, status = self.run_helper(
            "--apply", "--dry-run", "--boost=1", "--frequency-max=3500000")

        self.assertEqual(status, 0, result.get("errors"))
        self.assertTrue(result["ok"])
        self.assertEqual(result["errors"], [])
        self.assertIn("intel_pstate/no_turbo = 0", result["operations"][0])
        self.assertTrue(any("scaling_max_freq = 3500000" in op
                            for op in result["operations"]))
        # dry-run must not edit the fake sysfs tree
        self.assertEqual((self.flroot / "intel_pstate/no_turbo").read_text(), "1")
        self.assertEqual((self.flroot / "cpu0/cpufreq/scaling_max_freq").read_text(), "2000000")

    def test_turbo_max_without_enabling_boost_is_rejected(self):
        self.add_core(0, "schedutil", max_freq=2000000, cpuinfo_max=2700000)
        self.set_no_turbo(1)

        result, status = self.run_helper(
            "--apply", "--dry-run", "--frequency-max=3500000")

        self.assertEqual(status, 1)
        self.assertFalse(result["ok"])
        self.assertTrue(any("above the hardware maximum" in error
                            for error in result["errors"]))
        self.assertEqual(result["operations"], [])

    def test_core_online_precedes_governor_writes(self):
        self.add_core(0, "schedutil", cpuinfo_max=3500000)
        self.add_core(1, "schedutil", online=False, cpuinfo_max=3500000)

        result, status = self.run_helper(
            "--apply", "--dry-run",
            "--governor=performance", "--core=1:on")

        self.assertEqual(status, 0, result.get("errors"))
        self.assertTrue(result["ok"])
        operations = result["operations"]
        online_index = next(i for i, op in enumerate(operations)
                            if "cpu1/online = 1" in op)
        governor_index = next(i for i, op in enumerate(operations)
                              if "cpu1/cpufreq/scaling_governor = performance" in op)
        self.assertLess(online_index, governor_index)

    def test_boost_write_precedes_frequency_writes(self):
        self.add_core(0, "schedutil", max_freq=2000000, cpuinfo_max=2700000)
        self.set_no_turbo(1)

        result, status = self.run_helper(
            "--apply", "--dry-run",
            "--governor=schedutil", "--frequency-min=1200000",
            "--frequency-max=3500000", "--boost=1")

        self.assertEqual(status, 0, result.get("errors"))
        self.assertTrue(result["ok"])
        operations = result["operations"]
        boost_index = next(i for i, op in enumerate(operations)
                           if "intel_pstate/no_turbo = 0" in op)
        limit_index = next(i for i, op in enumerate(operations)
                           if "scaling_max_freq = 3500000" in op)
        self.assertLess(boost_index, limit_index)

    def test_irqbalance_status_and_disable_dry_run(self):
        self.add_core(0, "schedutil")
        self.set_systemctl("enabled", 0)

        state, status = self.run_helper("--json")
        self.assertEqual(status, 0)
        service = state["irqbalanceService"]
        self.assertTrue(service["available"])
        self.assertTrue(service["enabled"])
        self.assertEqual(service["state"], "enabled")
        self.assertEqual(service["manager"], "systemd")

        self.systemctl_log.unlink()
        result, status = self.run_helper(
            "--apply", "--irqbalance=disable", "--dry-run")
        self.assertEqual(status, 0, result.get("errors"))
        self.assertTrue(result["ok"])
        self.assertTrue(result["dryRun"])
        self.assertEqual(result["operations"],
                         ["systemctl disable --now irqbalance.service"])
        # Dry-run may inspect the unit but must never call disable/enable.
        calls = self.systemctl_log.read_text().splitlines()
        self.assertEqual(calls, ["is-enabled irqbalance.service"])

    def test_irqbalance_enable_dry_run_uses_enable(self):
        self.add_core(0, "schedutil")
        self.set_systemctl("disabled", 1)

        result, status = self.run_helper(
            "--apply", "--irqbalance=enable", "--dry-run")
        self.assertEqual(status, 0, result.get("errors"))
        self.assertTrue(result["ok"])
        self.assertEqual(result["operations"],
                         ["systemctl enable --now irqbalance.service"])

    def test_openrc_irqbalance_status_and_disable_dry_run(self):
        self.add_core(0, "schedutil")
        self.set_openrc(enabled=True, running=True)

        state, status = self.run_helper("--json")
        self.assertEqual(status, 0)
        service = state["irqbalanceService"]
        self.assertTrue(service["available"])
        self.assertTrue(service["enabled"])
        self.assertEqual(service["manager"], "openrc")

        self.openrc_log.unlink()
        result, status = self.run_helper(
            "--apply", "--irqbalance=disable", "--dry-run")
        self.assertEqual(status, 0, result.get("errors"))
        self.assertTrue(result["ok"])
        self.assertEqual(result["operations"], [
            "rc-update del irqbalance default",
            "rc-service irqbalance stop",
        ])
        calls = self.openrc_log.read_text().splitlines()
        self.assertTrue(calls)
        self.assertTrue(all(call == "rc-update show" for call in calls))
        self.assertFalse((self.state_dir / "irqbalance-runlevels").exists())

    def test_openrc_enable_dry_run_uses_saved_runlevels(self):
        self.add_core(0, "schedutil")
        self.set_openrc(enabled=False, running=False)
        self.state_dir.mkdir(parents=True, exist_ok=True)
        (self.state_dir / "irqbalance-runlevels").write_text("default\n")

        result, status = self.run_helper(
            "--apply", "--irqbalance=enable", "--dry-run")
        self.assertEqual(status, 0, result.get("errors"))
        self.assertTrue(result["ok"])
        self.assertEqual(result["operations"], [
            "rc-update add irqbalance default",
            "rc-service irqbalance start",
        ])

    def test_immutable_detection_by_ostree_marker(self):
        self.add_core(0, "schedutil")
        os_release = self.tmp / "os-release"
        mounts = self.tmp / "mounts"
        marker = self.tmp / "ostree-booted"
        self._write(os_release, 'ID=fedora\nVARIANT_ID=kinoite\nPRETTY_NAME="Fedora Kinoite"\n')
        self._write(mounts, "/dev/sda / btrfs rw,relatime 0 0\n")
        self._write(marker, "")

        state, status = self.run_helper("--json", env_extra={
            "OS_RELEASE_FILE": str(os_release),
            "PROC_MOUNTS_FILE": str(mounts),
            "OSTREE_MARKER": str(marker),
        })

        self.assertEqual(status, 0)
        info = state["immutable"]
        self.assertTrue(info["detected"])
        self.assertEqual(info["reason"], "ostree")
        self.assertTrue(info["ostree"])
        self.assertFalse(info["steamos"])
        self.assertEqual(info["id"], "fedora")
        self.assertEqual(info["variant"], "kinoite")
        self.assertEqual(info["prettyName"], "Fedora Kinoite")

    def test_immutable_detection_by_read_only_usr(self):
        self.add_core(0, "schedutil")
        os_release = self.tmp / "os-release"
        mounts = self.tmp / "mounts"
        self._write(os_release, "ID=artix\n")
        self._write(mounts, "/dev/sda / btrfs rw 0 0\n/dev/sda /usr btrfs ro 0 0\n")

        state, status = self.run_helper("--json", env_extra={
            "OS_RELEASE_FILE": str(os_release),
            "PROC_MOUNTS_FILE": str(mounts),
            "OSTREE_MARKER": str(self.tmp / "missing-ostree-marker"),
        })

        self.assertEqual(status, 0)
        info = state["immutable"]
        self.assertTrue(info["detected"])
        self.assertEqual(info["reason"], "read-only-root")
        self.assertFalse(info["rootReadOnly"])
        self.assertTrue(info["usrReadOnly"])

    def test_immutable_detection_is_disabled_on_unlocked_steamos(self):
        self.add_core(0, "schedutil")
        os_release = self.tmp / "os-release"
        mounts = self.tmp / "mounts"
        marker = self.tmp / "ostree-booted"
        self._write(os_release, "ID=steamos\nPRETTY_NAME=SteamOS\n")
        self._write(mounts, "/dev/sda / btrfs rw 0 0\n")
        # The OSTree marker survives `steamos-readonly disable`; it must not
        # keep the widget in immutable mode after the image is writable.
        self._write(marker, "")
        self.set_steamos_readonly("disabled", 1)

        state, status = self.run_helper("--json", env_extra={
            "OS_RELEASE_FILE": str(os_release),
            "PROC_MOUNTS_FILE": str(mounts),
            "OSTREE_MARKER": str(marker),
            "STEAMOS_READONLY_CMD": str(self.bin / "steamos-readonly"),
        })

        self.assertEqual(status, 0)
        info = state["immutable"]
        self.assertFalse(info["detected"])
        self.assertEqual(info["reason"], "none")
        self.assertTrue(info["steamos"])
        self.assertTrue(info["ostree"])

    def test_immutable_detection_is_enabled_on_locked_steamos(self):
        self.add_core(0, "schedutil")
        os_release = self.tmp / "os-release"
        mounts = self.tmp / "mounts"
        self._write(os_release, "ID=steamos\nPRETTY_NAME=SteamOS\n")
        self._write(mounts, "/dev/sda / btrfs rw 0 0\n")
        self.set_steamos_readonly("enabled", 0)

        state, status = self.run_helper("--json", env_extra={
            "OS_RELEASE_FILE": str(os_release),
            "PROC_MOUNTS_FILE": str(mounts),
            "OSTREE_MARKER": str(self.tmp / "missing-ostree-marker"),
            "STEAMOS_READONLY_CMD": str(self.bin / "steamos-readonly"),
        })

        self.assertEqual(status, 0)
        info = state["immutable"]
        self.assertTrue(info["detected"])
        self.assertEqual(info["reason"], "steamos")
        self.assertTrue(info["steamos"])

    def test_steamos_without_status_command_uses_mounts(self):
        self.add_core(0, "schedutil")
        os_release = self.tmp / "os-release"
        mounts = self.tmp / "mounts"
        self._write(os_release, "ID=steamos\nPRETTY_NAME=SteamOS\n")
        self._write(mounts, "/dev/sda / btrfs rw 0 0\n")

        state, status = self.run_helper("--json", env_extra={
            "OS_RELEASE_FILE": str(os_release),
            "PROC_MOUNTS_FILE": str(mounts),
            "OSTREE_MARKER": str(self.tmp / "missing-ostree-marker"),
            "STEAMOS_READONLY_CMD": str(self.tmp / "missing-steamos-readonly"),
        })

        self.assertEqual(status, 0)
        info = state["immutable"]
        self.assertFalse(info["detected"])
        self.assertEqual(info["reason"], "none")
        self.assertTrue(info["steamos"])

    def test_immutable_detection_absent_on_mutable_system(self):
        self.add_core(0, "schedutil")
        os_release = self.tmp / "os-release"
        mounts = self.tmp / "mounts"
        self._write(os_release, "ID=artix\n")
        self._write(mounts, "/dev/sda / btrfs rw 0 0\n")

        state, status = self.run_helper("--json", env_extra={
            "OS_RELEASE_FILE": str(os_release),
            "PROC_MOUNTS_FILE": str(mounts),
            "OSTREE_MARKER": str(self.tmp / "missing-ostree-marker"),
        })

        self.assertEqual(status, 0)
        info = state["immutable"]
        self.assertFalse(info["detected"])
        self.assertEqual(info["reason"], "none")
        self.assertFalse(info["rootReadOnly"])
        self.assertFalse(info["usrReadOnly"])

    def test_irqbalance_rejects_combined_or_invalid_arguments(self):
        self.add_core(0, "schedutil")
        self.set_systemctl("enabled", 0)

        result, status = self.run_helper(
            "--apply", "--irqbalance=disable", "--governor=performance",
            "--dry-run")
        self.assertEqual(status, 1)
        self.assertFalse(result["ok"])
        self.assertTrue(any("cannot combine" in error
                            for error in result["errors"]))

        result, status = self.run_helper(
            "--apply", "--irqbalance=bogus", "--dry-run")
        self.assertEqual(status, 1)
        self.assertFalse(result["ok"])
        self.assertTrue(any("--irqbalance=bogus" in error
                            for error in result["errors"]))


if __name__ == "__main__":
    unittest.main()
