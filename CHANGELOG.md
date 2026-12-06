# Changelog

All notable changes are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and the project uses [Semantic Versioning](https://semver.org/).

## [0.1.0] - Unreleased

First public version.

### Added

- `bluetooth-proximity-lock` daemon: three-answer probe (name request, then `l2ping` to prove an absence),
  locks after `MISSED_PROBES` consecutive absences and `ABSENCE_DELAY` seconds, once per absence; never unlocks.
- One hardened systemd template unit, one instance per protected user.
- Dry-run mode (`DRY_RUN=yes`), the default on a first install.
- Installer with distribution detection (Debian/Ubuntu, Fedora, Arch), phone picker by Bluetooth class, a probe
  before installing, and a one-line install that downloads a release pinned by SHA-256.
- The link `l2ping` opens is disconnected right after the probe (unless it existed before), so the desktop does
  not see the phone connect and disconnect; consecutive inconclusive probes back off up to 60 s.
- `verify.sh` and `uninstall.sh`, also installed under `/usr/local/share/bluetooth-proximity-lock/`.
- Tests against a fake Bluetooth, logind and systemd layer; CI on Debian testing, Ubuntu, Fedora and Arch.

[0.1.0]: https://github.com/maximeallanic/bluetooth-proximity-lock/releases/tag/v0.1.0
