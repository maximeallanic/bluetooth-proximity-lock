# How it works

bluetooth-proximity-lock is one small Bash daemon, `bluetooth-proximity-lock`, run by a systemd template unit,
one instance per protected user (`bluetooth-proximity-lock@alice.service`). Every few seconds it asks "is the
phone still there?" over Bluetooth Classic. When the answer has been a proven "no" for long enough, it asks
logind to lock the user's session. It never unlocks anything, and it never changes Bluetooth settings.

## One probe, three answers

Each probe returns **present**, **absent** or **inconclusive**:

1. **Name request first** (`hcitool name`). A Remote Name Request needs no connection, so the desktop does not
   show the phone as "connected". A non-empty name means **present**, and the probe stops there; this is the
   usual case.
2. **An empty name proves nothing.** Some controllers refuse every name request while any program on the
   computer runs a Bluetooth discovery (the original setup measured 0 answers out of 43 on an Intel AX211
   while a Quick Share client kept BlueZ discovering, with the phone a metre away). Counting that as an
   absence locked the session six times in twenty minutes.
3. **So `l2ping` decides.** Paging still works during a discovery. An echo reply means **present**. A page
   timeout (`Host is down`) or an unanswered echo is the physical proof that the phone is out of range:
   **absent**.
4. **Any other `l2ping` failure is inconclusive**: a link being set up or torn down, the adapter switched off,
   `Operation already in progress`. It says nothing about the phone, so it neither counts as an absence nor
   resets the count. It is logged once per streak.

The name request is allowed to run longer than the controller's page timeout (5.12 s by default). Killed
earlier, it keeps paging in the controller and the following `l2ping` fails with "Operation already in
progress": an absent phone would then never be counted.

`hcitool` is deprecated upstream and has no maintained replacement for a name request without a connection:
`bluetoothctl` and `btmgmt` cannot send one. It is still packaged by every distribution we support (see
[compatibility.md](compatibility.md)), but it is optional. Without it, every probe is an `l2ping`, which
works the same way; the cost is that the phone appears "connected" for a few seconds at every probe.

## Busy radio and the link `l2ping` leaves

When `l2ping` is needed it opens a short Bluetooth link. On a bonded phone, `bluetoothd` connects the audio
profiles about 2 seconds after any such link appears; the phone refuses and the link drops, so the desktop would
show the phone connecting and disconnecting every few seconds. The daemon therefore disconnects the link right
after the probe (needs `hcitool`), unless the phone was already connected before the probe (tethering, a file
transfer): that link is not ours and is left alone. When a probe is inconclusive, the wait before the next one
doubles (up to 60 seconds) and returns to `PROBE_INTERVAL` at the first conclusive probe, so a busy controller is
not hit again at full rate.

## When does it lock?

Only when **both** hold:

- at least `MISSED_PROBES` consecutive probes (default 3) said **absent**, and
- the first of them was at least `ABSENCE_DELAY` seconds ago (default 120).

A **present** answer resets both. With the defaults and a 5-second interval, a phone that leaves locks the
session about two minutes later.

It locks **once per absence**: if you unlock by hand while the phone is still away (you left it in another
room), it does not lock you again until the phone has come back and left again.

## Which session?

- The user's graphical session (`loginctl show-user NAME -p Display`) is locked with
  `loginctl lock-session ID`. logind sends the `Lock` signal to that session; your desktop's screen locker
  does the locking.
- If the user has sessions but no graphical one, each of their sessions gets `lock-session`.
- If the user has no session at all (logged out, or only lingering), there is nothing of theirs to lock, so
  probing pauses until they log in. Another user's session is never touched.
- While the graphical session reports itself locked (logind's `LockedHint`, set by GNOME and KDE Plasma),
  probing pauses too: this tool never unlocks, so probing would only keep the radio busy.

## Why not signal strength (RSSI)?

Tools like BlueProximity lock on a signal-strength threshold. Measured on the original setup, the link RSSI
only exists while a connection is open (so it needs a permanent connection), and the RSSI that BlueZ reports
for Bluetooth Low Energy advertisements stayed frozen; modern phones also rotate their LE addresses. Whether
the phone answers a page is the one measurement that stayed reliable, so the decision is reachability, not a
signal level. The cost: the lock reacts to "out of Bluetooth range", not to "a few steps away". In the original
setup, the far end of the room still counted as present every time.

## Dry run

With `DRY_RUN=yes` the daemon does everything except the lock: the journal says
`phone absent for 125 s (3 probes): would lock (dry run)`. The installer starts in this mode on a first
install so that you can check it on your own desk, with your own phone and your own Bluetooth neighbours,
before it locks anything.

## What runs as root, and why

The unit runs the daemon as root, sandboxed:

- `l2ping` and `hcitool` open raw Bluetooth sockets, which needs `CAP_NET_RAW`.
- logind lets a caller lock a session when it is root or the session's owner; the decision is made on the uid,
  not on a capability.

Running the daemon as the protected user (`User=%i` with `AmbientCapabilities=CAP_NET_RAW`) should satisfy both
and would hold fewer privileges. It is not done yet because only the root unit has been exercised on real
hardware; a tested contribution is welcome.

Every capability except `CAP_NET_RAW` is removed from the bounding set, and the unit adds `ProtectSystem=strict`,
`ProtectHome=yes`, `PrivateTmp`, `PrivateDevices`, `NoNewPrivileges`, address families restricted to
`AF_UNIX` and `AF_BLUETOOTH`, `IPAddressDeny=any`, a `@system-service` system call filter and the other
`Protect*` settings. The configuration file is parsed as `KEY=VALUE` data and validated; it is never sourced.

## Exit statuses

| Status | Meaning | Restarted by systemd? |
|---|---|---|
| 64 | bad command line | no |
| 69 | `l2ping`, `loginctl` or `timeout` is missing | no |
| 78 | configuration missing or invalid | no |
| other | unexpected failure | yes, up to 5 times a minute |
