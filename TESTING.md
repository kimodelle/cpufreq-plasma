# Testing

Run the complete regression and project-validation suite with:

```sh
make test
```

The same entry point can be run directly:

```sh
./tests/run.sh
```

The suite:

- runs the cpufreqctl regression tests against a temporary fake sysfs tree,
  including irqbalance service detection, immutable-system detection, and
  dry-run disable/enable validation;
- parses every JSON/XML/`.policy` file in the project;
- runs `qmllint` over every QML file and checks the plan-listed files exist;
- runs `node --check` on `contents/ui/cpufreq.js`;
- runs `bash -n` on the helper and both installers;
- installs the plasmoid with `kpackagetool6` into a throwaway `XDG_DATA_HOME`;
- compares the real CPU governor, configured frequency limits, boost state and
  online cores before and after the suite.

It needs `python3`, `node`, `qmllint`, `bash` and `kpackagetool6`. The package
check also uses `bwrap` to exercise the system installer in a user namespace;
it does not need root, does not call polkit, and never applies CPU settings or
changes the host's irqbalance service. The irqbalance tests use fake `systemctl`
and OpenRC commands and only exercise status reads and `--dry-run` actions.

## Immutable-system check

The helper treats a read-only `/` or `/usr` and the `/run/ostree-booted` marker
as immutable-system signals on ordinary distributions. On SteamOS it asks
`steamos-readonly status` instead, because `ID=steamos` and the OSTree marker
remain present after `sudo steamos-readonly disable`; a missing status command
falls back to the actual mount state. The `test_cpufreqctl.py` cases override
`OS_RELEASE_FILE`, `PROC_MOUNTS_FILE`, `OSTREE_MARKER` and
`STEAMOS_READONLY_CMD` with temporary files, so they run on any development
host. The headless QML harness supplies an `immutable` state object and verifies
that the warning is visible and the **Enable CPU controls…** button is disabled.
No test changes immutability or runs the privileged installer.

## Full check

Run the normal suite and the harness self-test together with:

```sh
make check
```

This runs `make test` followed by `make test-self`.

## Package verification

Check that the installed plasmoid is byte-identical to this source tree:

```sh
make verify-package
```

Run `./install.sh` first if the installed copy is stale. This target only
compares files; it does not install or modify anything.

To refresh the installed plasmoid and verify it in one step:

```sh
make install-verify
```

This runs `./install.sh` and then `make verify-package`; a failed install stops
the target.

For the complete release check, run:

```sh
make release-check
```

This runs `make check` once, then `make install-verify`, builds all release
artifacts, and runs their package checks using that already-verified tree. The
standalone `make package` and `make package-check` targets still run `check`
themselves when invoked directly.

## Deferred live irqbalance switch test

The development host is Artix/OpenRC without `irqbalance` installed, so the
live service path has not been exercised there. Run this test later on a
machine with an installed and manageable `irqbalance` service, and restore the
service to its original state afterward.

1. Record whether `irqbalance` is enabled at boot and whether it is running:

   ```sh
   rc-update show | grep irqbalance || true
   rc-service irqbalance status || true
   pgrep -x irqbalance || true
   ```

   On systemd, use `systemctl is-enabled irqbalance.service` and
   `systemctl is-active irqbalance.service` instead.
2. Open the widget popup while `irqbalance` is running. Confirm that the
   **IRQ balancing** switch is visible and that the CPU cores area shows
   `IRQBALANCE DETECTED. READ INFORMATION IN THE SETTINGS AREA`.
3. Turn the switch on and authenticate. Confirm that the service is stopped
   and disabled at boot, and that the note disappears because irqbalance is no
   longer detected.
4. Turn the switch off and confirm that the service is enabled and running
   again. On OpenRC, the runlevels saved by the helper must be restored, and
   the note should return once the process is detected.
5. If the service was originally disabled or stopped, restore that exact state
   instead of leaving it enabled.

## Installation

For a user who downloads only the widget, install the installable package with
the Plasma dialog or:

```sh
kpackagetool6 -t Plasma/Applet -i dist/cpufreq-plasma-<version>.plasmoid
```

Monitoring works without root. Changing the governor, frequency limits, boost,
or per-core online state requires the privileged helper and polkit action.
The widget shows a **Monitoring only** banner with an **Enable CPU controls…**
button; that button runs the bundled installer through the desktop's polkit
password dialog. Nothing is elevated automatically.

For a headless or source-checkout installation, the same files can be installed
with:

```sh
sudo ./install.sh --system
```

This installs exactly:

```text
/usr/local/libexec/cpufreq-widget/cpufreqctl
/usr/share/polkit-1/actions/io.github.kde.plasma.cpufreq.policy
```

with modes `0755` and `0644`, owned by `root:root`. Re-running is an in-place
upgrade. To remove them:

```sh
sudo ./install.sh --uninstall-system
```

`install.sh` without arguments installs or upgrades the applet for the current
user through `kpackagetool6`.

## Packaging

Build the complete release set after the portable check suite passes:

```sh
make package
```

This produces, from the single version in `metadata.json`:

```text
dist/cpufreq-plasma-<version>.plasmoid          installable Plasma widget
dist/cpufreq-plasma-<version>.tar.gz           source archive
dist/cpufreq-plasma-<version>-system.tar.gz    helper/policy installer
dist/*.sha256                                  checksums for each artifact
```

The `.plasmoid` is a ZIP whose root contains only `metadata.json` and
`contents/`; its executable helpers retain their modes. The source archive has
a top-level project directory. The system archive contains `install.sh`, the
bundled `install-system.sh`, the helper, and the polkit policy.

A `.plasmoid`-only user can install the system files from the system archive
with one command:

```sh
tar -xzf dist/cpufreq-plasma-<version>-system.tar.gz && sudo ./cpufreq-plasma-<version>-system/install.sh --system
```

To build only that small system archive (without rebuilding the other two
artifacts), use:

```sh
make system-package
```

Alternatively, use the widget's **Enable CPU controls…** button. Both routes
use the same bundled installer, paths, and policies. Monitoring remains
available without the system files; privileged changes return the
`helper-missing` error until they are installed. If the installed helper
disappears while the widget is running, it falls back to the bundled helper and
retries the installed path after a 30-second cool-down. No popup instructs users
to run a terminal command.

Verify all artifacts, including a temporary `kpackagetool6` installation and
the system installer in a sandboxed user namespace:

```sh
make package-check
```

The checker verifies archive roots and checksums, installs the `.plasmoid` into
a throwaway packageroot, exercises the system install/uninstall/idempotency
paths, checks policy paths and permissions, and verifies helper detection when
the system files are absent and present. It does not modify the host's system
files or CPU settings.


## Self-test

To verify that the harness itself reports failures correctly:

```sh
make test-self
```

or:

```sh
./tests/run.sh --self-test
```

This copies the project to a temporary directory, breaks a QML file and a
regression assertion there, and checks that `make test` and
`./tests/run.sh` exit nonzero and name the failing check. The temporary copy is
discarded, and the original tree's file hashes are compared before and after.

## Manual mouse/keyboard acceptance flow

When synthetic pointer or keyboard injection is unavailable, use the real input
devices yourself. The interactive flow is:

```sh
./tools/manual_test_flow.sh
```

It backs up the applet configuration and installed popup QML, makes the
installed popup temporarily tall, and adds exactly one temporary CPU Frequency
applet. No CPU setting is applied.

The flow then pauses for **your** actions:

1. Click the temporary CPU Frequency item with your mouse and leave the popup
   open. The flow takes a Spectacle screenshot after an eight-second countdown.
2. Inspect the screenshot against the checklist printed by the script.
3. Click outside the popup to close it with the mouse.
4. Reopen the item, press Tab a few times to move focus, then press Escape to
   close it with the keyboard.

It never restarts KWin, never closes user applications, and never uses synthetic
input. Cleanup restores both config files and the installed popup QML, reloads
only PlasmaShell to remove the temporary applet, and verifies the panel count,
config hashes, installed package and unchanged CPU state.

A failed or interrupted run still executes the cleanup trap.
