# Compatibility

Three things must line up: a Linux system with **systemd and logind**, the **BlueZ** tools, and a desktop
whose screen locker **reacts to logind's `Lock` signal** (what `loginctl lock-session` sends).

"Tested" below means what it says. Everything else is stated with where the claim comes from, so you know
how much to trust it. Reports for other setups are welcome: see [CONTRIBUTING.md](../CONTRIBUTING.md).

## Desktops

| Desktop | Locks on `loginctl lock-session` | Reports `LockedHint` | Status |
|---|---|---|---|
| GNOME (Shell 51, Wayland) | yes | yes | **Tested** on real hardware with the daemon's probe logic (see below) |
| KDE Plasma (kscreenlocker) | yes: listens to the session's `Lock` signal | yes: calls `SetLockedHint` | From the kscreenlocker source (`logind.cpp`); untested |
| Cinnamon (cinnamon-screensaver) | yes: listens to the session's `Lock` signal | not checked | From the cinnamon-screensaver source; untested |
| Xfce with xfce4-screensaver | yes: listens to the session's `Lock` signal | not checked | From the xfce4-screensaver source; untested |
| Hyprland with hypridle | only if `lock_cmd` is set in `hypridle.conf` | depends on the locker | From the hypridle README; untested |
| Sway (or another wlroots compositor) with swayidle | only with a `lock` event, e.g. `swayidle lock 'swaylock -f'` | depends on the locker | From the swayidle man page; untested |
| X11 window managers | only with a handler such as `xss-lock` | depends on the locker | untested |

If your desktop does not react, `loginctl lock-session` does nothing visible. Check it yourself before
relying on this tool: from a terminal in your session, run `loginctl lock-session` and see whether the screen
locks.

When the desktop does not report `LockedHint`, everything still works; the daemon simply keeps probing while
the screen is locked (it still locks only once per absence).

## Distributions

| Distribution | Packages the installer offers | Status |
|---|---|---|
| Debian testing | `bluez` (bluetoothctl, l2ping, hcitool) | Package contents checked in a container (bluez 5.87); test suite passes in CI |
| Debian 13, Ubuntu 24.04 | `bluez` | Ubuntu 24.04 checked in a container (bluez 5.72): all three tools present; test suite passes |
| Fedora 44 | `bluez` (bluetoothctl), `bluez-libs-devel` (l2ping), `bluez-deprecated` (hcitool, optional) | Checked in a container; test suite passes |
| Arch Linux | `bluez-utils` (bluetoothctl, l2ping), `bluez-deprecated-tools` (hcitool, optional); `bluez` for the service | Checked in a container (bluez 5.87); test suite passes |
| RHEL 9+ and rebuilds | `bluez`, `bluez-libs-devel` | hcitool is not built there: probes use l2ping only. Not checked |
| Others | none: the installer stops and names the missing commands | Install BlueZ's `bluetoothctl` and `l2ping` yourself, then re-run |

"Checked in a container" means the packages were installed in the distribution's official container image and
the commands were found where expected, and the test suite (fake Bluetooth layer) passed there. A container has
no Bluetooth adapter: the real radio path has only been exercised on the setup below.

## Hardware actually exercised

The probe logic (name request, then `l2ping`, three answers, missed-probe count and delay) comes from a private
setup that has run it daily since October 2026: Debian testing, GNOME 51, an Intel AX211 Bluetooth controller and
an Android phone. It was calibrated there over four phone positions, from against the laptop to the far end of the room:
267 probes in 31 minutes, no false absence, while another program held a Bluetooth discovery open.

This public packaging (template unit per user, installer, verify, uninstall) is new. Its tests run against a
fake Bluetooth and systemd layer; it has not yet been installed on real hardware from this repository.

## Phones

Only an Android phone has been tested. Any phone paired over **Bluetooth Classic** (BR/EDR) should work, as long
as it answers pages from the computer it is paired with; iPhones are expected to, but nobody has checked yet. Devices that only speak Bluetooth Low Energy (most
trackers, many watches) cannot be probed with `l2ping`. The installer lists paired devices whose Class of Device
says "phone"; `--phone` accepts any paired device.
