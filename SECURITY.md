# Security policy

## Reporting a vulnerability

Please report security issues **privately** through GitHub: *Security* tab, *Report a vulnerability*
(private vulnerability reporting). Do not open a public issue. Include the version
(`bluetooth-proximity-lock --version`), your distribution and what an attacker can do. You will get an answer
within a week; fixes are released as soon as they are verified.

## What this tool is, and is not

It is a **convenience lock**: it locks your session when you walk away with your phone and forget to lock it.
It is not an authentication factor and **never unlocks** anything; it does not touch PAM, your password or your
keyring.

Know its limits before relying on it:

- **It can be kept from locking.** Someone who knows your phone's Bluetooth address and has an adapter that can take
  that address near your computer can answer the probes in its place. Keep your desktop's idle lock on; this tool
  shortens the window, it does not replace that lock.
- **It reacts to Bluetooth range, not to distance.** That range depends on walls and on both radios; it can be
  well beyond the next room. With the defaults it locks about two minutes after the phone leaves it.
- **It depends on your desktop** reacting to logind's `Lock` signal (see [docs/compatibility.md](docs/compatibility.md)).

## What runs with privileges, and what we promise about it

- **The daemon runs as root, sandboxed** by its systemd unit: every capability except `CAP_NET_RAW` is dropped,
  the file system is read-only to it (`ProtectSystem=strict`, `ProtectHome=yes`), it can only open Unix and
  Bluetooth sockets, has no IP access and runs under a `@system-service` system call filter. It runs as root
  because logind lets root lock any session and the raw Bluetooth sockets of `l2ping` and `hcitool` need
  `CAP_NET_RAW`; running it as the protected user instead is a possible future reduction (see the link below). [docs/how-it-works.md](docs/how-it-works.md) explains each part.
- **The configuration is data.** `/etc/bluetooth-proximity-lock/USER.conf` is parsed as `KEY=VALUE` and
  validated; it is never sourced or executed.
- **It only ever locks the protected user's own sessions**, never every session on the machine.
- **The one-line install runs pinned code only.** `install.sh` read from a pipe downloads one release tarball
  whose SHA-256 is written in `install.sh` itself, refuses it on any mismatch, and refuses to run at all when no
  release is pinned. The installer asks before running your package manager and uses `sudo` only to install
  the program, the unit and the configuration, and to probe the phone once.

Reports about a way to make the daemon lock another user's session, run code from its configuration, or escape
its sandbox are especially welcome.

## Out of scope

Vulnerabilities in BlueZ, systemd/logind or your desktop's screen locker: report them to those projects.

## Supported versions

Only the latest release.
