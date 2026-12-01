# CPU Frequency — Plasma 6 widget

A Plasma 6 port of [CPUFreq by konkor](https://konkor.github.io/cpufreq/)
([GitHub](https://github.com/konkor/cpufreq)): per-core monitoring, governor
and limits, boost, core hotplug, profiles, and AC/battery switching.

![CPU Frequency popup](screenshots/cpufreq-popup.png)

![CPU Frequency controls](screenshots/cpufreq-controls.png)

![CPU Frequency profiles](screenshots/cpufreq-profiles.png)

Created and maintained by [kimodelle](https://github.com/kimodelle).

## Install

Download the latest `.plasmoid` from [Releases](https://github.com/kimodelle/cpufreq-plasma/releases/latest), then use **Add Widgets → Get New Widgets → Install Widget From Local File**, or:

```sh
kpackagetool6 -t Plasma/Applet -i cpufreq-plasma-1.0.0.plasmoid
```

Add **CPU Frequency** to a panel. Monitoring works without admin rights; CPU
controls need the optional helper, which can be enabled from the widget or the
system archive in Releases.

## Build

```sh
make package
make package-check
```

## Documentation

See [TESTING.md](TESTING.md) for tests, package verification, and installation
details.

## License

GPL-3.0-or-later. Based on CPUFreq by konkor; see [CREDITS](CREDITS) and
[LICENSE](LICENSE).
