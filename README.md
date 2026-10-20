# bluetooth-proximity-lock

[![CI](https://github.com/maximeallanic/bluetooth-proximity-lock/actions/workflows/ci.yml/badge.svg)](https://github.com/maximeallanic/bluetooth-proximity-lock/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

English | [Français](README.fr.md)

Locks your Linux desktop session when your phone goes away. Walk off with your phone in your pocket and, about
two minutes later, your screen is locked. It **never unlocks** anything: coming back means typing your password
as usual.

- **No false locks from a busy radio.** A probe that cannot tell is ignored; only a Bluetooth page timeout counts
  as "gone", and it takes several in a row plus a delay before anything happens.
- **Nothing to install on the phone.** It only needs to be paired with the computer.
- **Any desktop that honours `loginctl lock-session`**: GNOME (tested), KDE Plasma, Cinnamon, Xfce, and Sway or
  Hyprland with their idle daemon ([what is tested](docs/compatibility.md)).
- **Try it without risk**: the first install is a dry run that only writes "would lock" in the journal.

## Install

You need Linux with systemd, Bluetooth turned on, and your phone **paired** with the computer.

```sh
curl -fsSL https://raw.githubusercontent.com/maximeallanic/bluetooth-proximity-lock/main/install.sh | bash
```

> **Before the first release** the one-liner refuses to run (it only installs a release pinned by SHA-256).
> Until then, install from a clone:
>
> ```sh
> git clone https://github.com/maximeallanic/bluetooth-proximity-lock.git
> cd bluetooth-proximity-lock && ./install.sh
> ```

The installer runs as you and asks for `sudo` when it needs it. It:

1. checks for `bluetoothctl` and `l2ping` and offers to install the missing BlueZ packages (Debian, Ubuntu,
   Fedora, Arch);
2. lists your paired phones, recognised by their Bluetooth class rather than their name, and asks which one you
   carry;
3. asks whether to start with a **dry run** (the default);
4. probes the phone once, so that it never installs a service that would lock you out right away;
5. installs the program, a hardened systemd service for your user, and your configuration, then starts it.

Then try it: `journalctl -fu bluetooth-proximity-lock@$USER`, walk away with the phone (or switch its Bluetooth
off) for two minutes, and look for `would lock (dry run)`. When you are happy:

```sh
curl -fsSL https://raw.githubusercontent.com/maximeallanic/bluetooth-proximity-lock/main/install.sh | bash -s -- --lock
# or, from a clone: ./install.sh --lock
```

Check an installation at any time (it changes nothing):

```sh
bash /usr/local/share/bluetooth-proximity-lock/verify.sh
```

## How it decides

Every 5 seconds it asks the phone for its name. That needs no connection, so your desktop does not show the
phone as connected. If no name comes back, `l2ping` decides: an echo means present, a page timeout means absent,
and anything else (the adapter busy with another program's discovery, a link being set up) is **inconclusive**
and ignored. After 3 absences in a row **and** 120 seconds, it locks your session, once. Details and the
measurements behind this design: [docs/how-it-works.md](docs/how-it-works.md).

## Configure

`/etc/bluetooth-proximity-lock/$USER.conf`:

```ini
# Bluetooth address of the paired phone
PHONE_MAC=00:11:22:33:44:55
# Seconds the phone must have been gone...
ABSENCE_DELAY=120
# ...and consecutive probes that proved it gone
MISSED_PROBES=3
# Seconds between probes
PROBE_INTERVAL=5
# yes: log "would lock", never lock
DRY_RUN=no
```

Re-run the installer with `--delay`, `--misses`, `--interval`, `--phone`, `--lock` or `--dry-run` to change it;
it keeps everything else. All options: `./install.sh --help`. Every key: [docs/configuration.md](docs/configuration.md).

## Uninstall

```sh
bash /usr/local/share/bluetooth-proximity-lock/uninstall.sh
```

It stops and removes the service and your configuration, then the program once no other user uses it. Your
Bluetooth pairing and the BlueZ packages are left alone.

## Good to know

- **It locks when your phone's Bluetooth is off** or the phone is out of battery: to this tool, that phone is gone.
- **It is a convenience, not a security boundary.** Someone near your computer with a Bluetooth adapter set to
  your phone's address could keep it from locking. Keep your desktop's idle lock on. See [SECURITY.md](SECURITY.md).
- **Bluetooth range is not "a few steps".** It reacts when the phone is out of range, which can be beyond the
  next room.
- **Root, sandboxed.** The service runs as root, the setup proven in daily use: `l2ping` needs raw Bluetooth
  sockets and logind lets root lock any session. systemd takes every other capability and most of the system
  away from it ([why and how](docs/how-it-works.md#what-runs-as-root-and-why)).
- **Bluetooth Classic phones only.** Devices that only speak Bluetooth Low Energy cannot be probed with `l2ping`.

More: [compatibility](docs/compatibility.md) · [troubleshooting](docs/troubleshooting.md) ·
[contributing](CONTRIBUTING.md) · [changelog](CHANGELOG.md)

## License

[MIT](LICENSE) © 2026 Maxime Allanic
