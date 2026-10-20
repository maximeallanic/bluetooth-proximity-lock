# Troubleshooting

Start with the checker. It changes nothing and says what to do about each problem:

```sh
bash /usr/local/share/bluetooth-proximity-lock/verify.sh          # or ./verify.sh from a clone
sudo bash /usr/local/share/bluetooth-proximity-lock/verify.sh     # also probes the phone once
```

Then read the journal: `journalctl -u bluetooth-proximity-lock@$USER -n 50`.

## The installer says "no paired phone found"

Pair the phone with the computer first (your desktop's Bluetooth settings, or `bluetoothctl`). The installer
lists paired devices whose Bluetooth class is "phone". A tablet or a watch can be used with
`--phone XX:XX:XX:XX:XX:XX`; it must speak Bluetooth Classic, not only Low Energy.

## "does not answer" during the install

The installer probes the phone once before installing, because a service started while the phone is away would
lock the session two minutes later. Keep the phone near with Bluetooth on (unlock it once if it was asleep),
then re-run. `--force` installs anyway.

## The screen does not lock, but the journal says "locking session"

Your desktop does not react to logind's `Lock` signal. Test it by hand from your session:
`loginctl lock-session`. If nothing happens, your desktop needs a handler; see
[compatibility.md](compatibility.md) (swayidle `lock` event, hypridle `lock_cmd`, `xss-lock` on X11).

## The journal says "has no session: probing paused"

The protected user is not logged in, as far as logind knows. That is expected after logging out. If you are
logged in, check that the unit instance name is your user name: `systemctl list-units 'bluetooth-proximity-lock@*'`.

## Lots of "inconclusive probe" lines

Something local keeps the Bluetooth link busy: another program connecting to the phone, the adapter being
switched off, a flaky USB adapter. Inconclusive probes never cause a lock, but they do not prove presence
either: while they last, an absence is detected later.

## My phone shows "connected" for a few seconds, again and again

Either `hcitool` is not installed (every probe is then an `l2ping`, which opens a short link), or another program
keeps a Bluetooth discovery running, which makes the controller refuse name requests (a Quick Share client in the
background is a known case). The lock still works; install `hcitool` (re-run the installer) or stop the program
that keeps discovering (`bluetoothctl show` says `Discovering: yes`).

## The service does not start

`systemctl status bluetooth-proximity-lock@$USER` shows the exit status:

- **78**: the configuration is missing or invalid. The journal names the bad line; fix it or re-run the installer.
- **69**: `l2ping` or `loginctl` is missing. Re-run the installer; it installs the BlueZ tools.
- **64**: the instance name is not a valid user name.

## Remove it

```sh
bash /usr/local/share/bluetooth-proximity-lock/uninstall.sh          # for you
bash /usr/local/share/bluetooth-proximity-lock/uninstall.sh --all    # for every user, and the program
```
