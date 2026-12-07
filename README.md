# bluetooth-proximity-lock

[![CI](https://github.com/maximeallanic/bluetooth-proximity-lock/actions/workflows/ci.yml/badge.svg)](https://github.com/maximeallanic/bluetooth-proximity-lock/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

English | [Français](README.fr.md)

> **Beta: tested on one machine only.** The probe logic has run daily on a single laptop (Debian testing, GNOME 51
> on Wayland, Intel AX211, one Android phone). The installer, the systemd unit and everything else here are
> checked against fakes and in containers, never yet on other hardware. Start in dry run, expect rough edges,
> and please [report what you see](https://github.com/maximeallanic/bluetooth-proximity-lock/issues).

**Your phone leaves, your Linux desktop locks.** Walk off with your phone in your pocket and, about two
minutes later, your session is locked. Like Windows Dynamic Lock, it only locks: it **never unlocks**
anything, so coming back means typing your password as usual.

```sh
curl -fsSL https://raw.githubusercontent.com/maximeallanic/bluetooth-proximity-lock/main/install.sh | bash
```

By default the first install is a **dry run**: it writes `would lock (dry run)` in the journal and locks nothing until
you say so.

<p align="center">
  <img src="docs/marketing/how-it-decides.svg" width="900"
       alt="Every 5 seconds a name request goes to the phone. A name back means present. No name: l2ping
            decides. An echo means present, a page timeout means absent, anything else is inconclusive and
            ignored. After 3 absences in a row and 120 seconds, the session is locked once. It never unlocks.">
</p>

<p align="center">
  <img src="docs/assets/dry-run-demo.svg" width="900"
       alt="Terminal recording: with the phone present, the daemon sends a name request on every probe and logs nothing else. With the phone gone, it logs 'phone absent for 120 s (3 probes): would lock (dry run)' and locks nothing.">
</p>

*The real daemon in dry run, against fake `hcitool`, `l2ping` and `loginctl` (the unit tests' fakes), so it needs no
phone. The clock is faked too: 120 s do not pass during the recording. Recording:
[dry-run-demo.cast](docs/assets/dry-run-demo.cast) (`asciinema play`), made by
[make-demo.sh](docs/assets/make-demo.sh).*

## Why this one

Locking on Bluetooth proximity is an old idea on Linux: BlueProximity's last release dates from 2013. Many of
the tools since then share the same weak spots: they read signal strength, which jumps around; they keep the
phone connected all the time; and they unlock the session as well as lock it. This one makes other choices:

- **No false locks from a busy radio.** A probe has three answers, not two. Only a Bluetooth page timeout
  counts as "gone"; a probe that cannot tell (the adapter busy with another program's discovery, a link being
  set up) is ignored. It takes 3 absences in a row **and** 120 seconds before anything happens.
- **Reachability, not signal strength.** Link RSSI only exists over an open connection, the Low Energy RSSI
  that BlueZ reported stayed frozen, and phones rotate their Low Energy addresses. Whether the phone answers a
  page is the measurement that stayed reliable ([why](docs/how-it-works.md#why-not-signal-strength-rssi)).
- **No permanent connection, nothing on the phone.** The usual probe is a name request, which opens no
  connection: your desktop does not show the phone as connected. The phone only needs to be paired.
- **Lock-only, by design.** Unlocking on proximity would turn a radio signal into a password. This tool does
  not touch PAM, your password or your keyring.
- **Any desktop that honours `loginctl lock-session`.** No desktop extension to keep up to date.

## How it avoids false locks

1. Every 5 seconds it asks the phone for its name. A name back means **present**, and the count is reset.
2. No name proves nothing: some controllers refuse every name request while any program runs a Bluetooth
   discovery. So `l2ping` decides: an echo means **present**, a page timeout means **absent**.
3. Any other failure is **inconclusive**. It neither counts as an absence nor resets the count.
4. The session is locked when both hold: 3 absences in a row, **and** 120 seconds since the first of them.
   It locks once per absence: unlock by hand while the phone is still away and it leaves you alone until the
   phone has come back and left again.
5. While your session reports itself locked (GNOME and KDE Plasma do) or you are logged out, it stops probing.

The setup it comes from ran 267 probes in 31 minutes over four phone positions, from against the laptop to the
far end of the room, with no false absence while another program held a Bluetooth discovery open. Details:
[docs/how-it-works.md](docs/how-it-works.md).

## Install

You need Linux with systemd, Bluetooth turned on, and your phone **paired** with the computer.

```sh
git clone https://github.com/maximeallanic/bluetooth-proximity-lock.git
cd bluetooth-proximity-lock && ./install.sh
```

The installer runs as you and asks for `sudo` when it needs it. It:

1. checks for `bluetoothctl` and `l2ping` and offers to install the missing BlueZ packages (Debian, Ubuntu,
   Fedora, Arch);
2. lists your paired phones, recognised by their Bluetooth class rather than their name, and asks which one you
   carry;
3. asks whether to start with a **dry run** (the default);
4. probes the phone once, so that it never installs a service that would lock you out right away;
5. installs the program, a hardened systemd service for your user, and your configuration, then starts it.

Then try it: `journalctl -fu bluetooth-proximity-lock@$USER`, walk away with the phone (or switch its Bluetooth
off) for two minutes, and look for `would lock (dry run)`. When you are happy, switch to real locking:

```sh
./install.sh --lock
```

Check an installation at any time (it changes nothing):
`bash /usr/local/share/bluetooth-proximity-lock/verify.sh`

> **One-line install.** The `curl ... | bash` line at the top downloads release v0.1.0 and runs it only if its
> SHA-256 matches the one written in `install.sh`. To read the code first, use the clone above. Options go
> after `bash -s --`.

## Security model

- **It never unlocks.** No PAM module, no password, no keyring access. The worst a spoofed or flaky radio can
  do is lock your screen when it should not, or keep it from locking.
- **It is a convenience, not a security boundary.** Someone near your computer with a Bluetooth adapter set to
  your phone's address could keep it from locking. Keep your desktop's idle lock on; this shortens the window.
- **Root, sandboxed.** `l2ping` needs raw Bluetooth sockets and logind lets root lock any session, so the
  service runs as root inside a hardened unit: every capability but `CAP_NET_RAW` dropped, read-only system,
  no access to home directories, Unix and Bluetooth sockets only, no IP, a system call filter
  ([why and how](docs/how-it-works.md#what-runs-as-root-and-why)).
- **The configuration is data, never code.** It is parsed as `KEY=VALUE` and validated; it is never sourced.
- **Only your own sessions.** Each user gets their own service instance, which locks that user's sessions and
  no one else's.

Report vulnerabilities privately: [SECURITY.md](SECURITY.md).

## Compatibility

| What | Status |
|---|---|
| GNOME 51 on Wayland, Debian testing, Intel AX211, an Android phone | **Tested**: the probe logic runs daily on this setup |
| This repository's packaging (installer, per-user unit, verify, uninstall) | **Not yet run on real hardware**; its tests run against a fake Bluetooth and systemd layer |
| KDE Plasma, Cinnamon, Xfce (xfce4-screensaver) | Verified from their screen lockers' source; untested |
| Sway, Hyprland, X11 window managers | Only with an idle daemon or handler that reacts to `Lock`; untested |
| Debian, Ubuntu 24.04, Fedora 44, Arch | Packages checked in containers, test suite passes in CI; no radio there |
| iPhone | **Untested.** Expected to work over Bluetooth Classic; nobody has checked yet |
| Devices that only speak Bluetooth Low Energy (most trackers, many watches) | Not supported: `l2ping` cannot probe them |

Before relying on it, run `loginctl lock-session` from your session: if your screen does not lock, this tool
cannot lock it either. Full tables and sources: [docs/compatibility.md](docs/compatibility.md).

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

## FAQ

**Does it drain my phone's battery?** Not measured yet. It sends one probe every 5 seconds (a name request, or
an `l2ping` when that gets no answer), and none while your session reports itself locked. `PROBE_INTERVAL=10` halves the
number of requests, at the price of a slower reaction. A measurement would be a welcome contribution.

**Does it work with an iPhone?** Untested. Any phone paired over Bluetooth Classic that answers pages from its
computer should work, and iPhones are expected to. If you try it, please report the result either way.

**Will it lock me when my phone's Bluetooth is off or its battery is dead?** Yes. To this tool, that phone is
gone. Unlock with your password as usual.

**How far is "away"?** Out of Bluetooth range, not "a few steps". Depending on walls and radios, that can be
beyond the next room. With the defaults, the lock comes about two minutes after the phone leaves range.

**Several people share this computer.** Run the installer for each of them (`--user NAME`). Each user gets
their own instance, phone and settings, and only their own sessions are locked.

**Is it packaged for Fedora or Arch?** Not yet: there is no distribution package and no AUR entry. The
installer works on Debian, Ubuntu, Fedora and Arch and installs the BlueZ tools it needs. Packagers are welcome.

**Can it use my watch instead?** If the watch speaks Bluetooth Classic, yes:
`./install.sh --phone XX:XX:XX:XX:XX:XX`. Devices that only speak Low Energy cannot be probed.

**Why does the service run as root?** See [Security model](#security-model). Running it as the protected user
with only `CAP_NET_RAW` should work and would hold fewer privileges; it has not been tested on real hardware
yet, and a tested contribution is welcome.

## Uninstall

```sh
bash /usr/local/share/bluetooth-proximity-lock/uninstall.sh
```

It stops and removes the service and your configuration, then the program once no other user uses it. Your
Bluetooth pairing and the BlueZ packages are left alone.

## Help it along

The most useful thing right now is a report from real hardware: install it in dry run, leave it a day, and
[open an issue](https://github.com/maximeallanic/bluetooth-proximity-lock/issues) with your desktop,
distribution, phone and what the journal said. Reports from iPhones, KDE Plasma, Cinnamon and Xfce are the most
wanted. See [CONTRIBUTING.md](CONTRIBUTING.md).

More: [how it works](docs/how-it-works.md) · [compatibility](docs/compatibility.md) ·
[troubleshooting](docs/troubleshooting.md) · [changelog](CHANGELOG.md)

## License

[MIT](LICENSE) © 2026 Maxime Allanic
