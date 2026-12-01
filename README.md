# CPU Frequency — Plasma 6 widget

Created and maintained by [kimodelle](https://github.com/kimodelle).

A Plasma 6 port of [CPUFreq by konkor](https://konkor.github.io/cpufreq/)
([GitHub](https://github.com/konkor/cpufreq)), the GNOME CPU monitor and power
manager. The popup provides per-core frequency monitoring, governor and
frequency-limit controls, boost/turbo, core online switches, profiles, and
AC/battery switching.

## Install the widget

Download `cpufreq-plasma-<version>.plasmoid` from the GitHub Releases page, or
build it from source with `make package`. In Plasma:

**Add Widgets → Get New Widgets → Install Widget From Local File**

or install it from a terminal:

```sh
kpackagetool6 -t Plasma/Applet -i cpufreq-plasma-<version>.plasmoid
```

Add **CPU Frequency** to a panel from **Add Widgets**.

## Enable CPU controls

Monitoring works immediately. Changing the governor, frequency limits, boost,
per-core online state, or the irqbalance service needs two small system files
and a polkit action.

When those files are absent, the popup shows a **Monitoring only** banner and an
**Enable CPU controls…** button. The button asks for administrator authentication
through the desktop's normal polkit password dialog and runs the installer bundled
inside the widget. Nothing is elevated automatically.

On immutable distributions such as SteamOS, Fedora Silverblue/Kinoite, openSUSE
Aeon, or any system with a read-only root or `/usr`, the popup explains that the
helper cannot be installed until immutability is disabled and disables the
install button. Monitoring remains available. The Information page contains the
Steam Deck procedure as an example; the widget never changes immutability.

For a headless install, or if the desktop has no working polkit agent, use the
small system-files archive from the release:

```sh
tar -xzf cpufreq-plasma-<version>-system.tar.gz && sudo ./cpufreq-plasma-<version>-system/install.sh --system
```

This installs exactly:

```text
/usr/local/libexec/cpufreq-widget/cpufreqctl
/usr/share/polkit-1/actions/io.github.kde.plasma.cpufreq.policy
```

The helper is `0755` and the policy is `0644`, both owned by `root:root`.
Re-running the installer upgrades them in place. Remove them with:

```sh
sudo ./cpufreq-plasma-<version>-system/install.sh --uninstall-system
```

If only the widget is installed, governor and limit changes return the
`helper-missing` error; monitoring continues normally. If the installed helper
disappears while the widget is running, such as during a system update, the
widget falls back to its bundled helper and retries the installed path after a
30-second cool-down.

## IRQ balancing

When systemd or OpenRC reports an enabled or disabled `irqbalance` service, the
popup shows an **IRQ balancing** switch. Turning it on stops and disables the
service through the privileged helper; turning it off enables and starts it
again. On OpenRC, the helper records the service's runlevels before removing it
and restores them when the switch is turned off. This prevents `irqbalance` from
racing with CPU hotplug over IRQ affinity.

The control is service-level. It does not edit distro environment files or set
`IRQBALANCE_BANNED_CPUS`; use the distribution's irqbalance configuration if you
only want to exclude selected CPUs. If the service is unavailable, static,
masked, or not managed by systemd/OpenRC, the switch is hidden. Disabling
irqbalance leaves interrupts at their current affinity, so restore it if you are
not doing CPU hotplug or IRQ isolation work.

## Build and verify

```sh
make package
make package-check
```

`make package` builds all three release artifacts and their checksums from the
version in `metadata.json`:

```text
dist/cpufreq-plasma-<version>.plasmoid
dist/cpufreq-plasma-<version>.tar.gz
dist/cpufreq-plasma-<version>-system.tar.gz
```

The package check installs the `.plasmoid` with `kpackagetool6` in a temporary
packageroot and exercises the system installer, paths, permissions, reinstall,
and uninstall in a sandboxed user namespace. See `TESTING.md` for the full test
and manual-flow instructions.

## License

GPL-3.0-or-later. Based on CPUFreq by konkor; see `CREDITS` and `LICENSE`.
