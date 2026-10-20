# Configuration

Each protected user has one file, `/etc/bluetooth-proximity-lock/USER.conf`, written by the installer. It is
plain `KEY=VALUE` lines; `#` starts a comment line. The daemon reads it only when it starts, and refuses to
start (exit status 78, no restart loop) if a key is unknown or a value is invalid.

| Key | Default | Meaning |
|---|---|---|
| `PHONE_MAC` | (required) | Bluetooth address of the phone, `XX:XX:XX:XX:XX:XX`. It must be paired with this computer. |
| `ABSENCE_DELAY` | `120` | Minimum seconds between the first probe that found the phone absent and the lock. `0` is allowed. |
| `MISSED_PROBES` | `3` | Consecutive probes that must prove the phone absent before locking. At least 1. |
| `PROBE_INTERVAL` | `5` | Seconds between two probes. At least 1. A probe of an absent phone itself takes about 5 to 10 s. |
| `DRY_RUN` | `no` | `yes`: log `would lock (dry run)` instead of locking. The installer sets `yes` on a first install unless you pass `--lock`. |

Both conditions must hold to lock: `MISSED_PROBES` absences in a row **and** `ABSENCE_DELAY` seconds. See
[how-it-works.md](how-it-works.md).

## Changing it

The easiest way is to re-run the installer: it keeps your phone and your values, and changes only what you
pass.

```sh
./install.sh --lock                 # leave the dry run, really lock
./install.sh --dry-run              # back to logging only
./install.sh --delay 60 --misses 2  # react faster
./install.sh --phone 00:11:22:33:44:55
```

(Without a clone: `curl -fsSL https://raw.githubusercontent.com/maximeallanic/bluetooth-proximity-lock/main/install.sh | bash -s -- --lock`.)

Or edit the file and restart the service:

```sh
sudoedit /etc/bluetooth-proximity-lock/$USER.conf
sudo systemctl restart bluetooth-proximity-lock@$USER.service
bluetooth-proximity-lock --check-config --user $USER     # validates the file without starting anything
```

## Tuning

- **It locked while I was at my desk.** Look at the journal (`journalctl -u bluetooth-proximity-lock@$USER`).
  If you see `phone absent` lines while the phone was near, its Bluetooth may sleep deeply: raise
  `MISSED_PROBES` and `ABSENCE_DELAY`. `inconclusive probe` lines are already ignored and never cause a lock.
- **It reacts too slowly.** Lower `ABSENCE_DELAY` (the delay dominates with the defaults). Do not go below what
  your phone needs to answer reliably: try it in dry run first.
- **Battery.** The cost on the phone has not been measured. `PROBE_INTERVAL=10` halves the number of requests,
  at the price of a slower reaction.

## Files

| Path | What |
|---|---|
| `/usr/local/bin/bluetooth-proximity-lock` | the daemon (also `--probe MAC`, `--check-config`) |
| `/etc/systemd/system/bluetooth-proximity-lock@.service` | the hardened unit; one instance per user |
| `/etc/bluetooth-proximity-lock/USER.conf` | the configuration (mode 644: it holds the phone's address, nothing secret) |
| `/usr/local/share/bluetooth-proximity-lock/` | `verify.sh` and `uninstall.sh`, so that they are there without a clone |
