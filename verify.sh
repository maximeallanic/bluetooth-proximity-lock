#!/usr/bin/env bash
# Checks an installed bluetooth-proximity-lock without changing anything, and says what to do about each problem.
#
#   verify.sh [--user NAME]
#
# Run it as yourself. With sudo rights that need no password (or as root) it also probes the phone once.
set -uo pipefail

usage() { sed -n '2,/^# Run it/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=lib/common.sh
source "$HERE/lib/common.sh"
problems=0
fail() { bad "$1"; [ -z "${2:-}" ] || info "  -> $2"; problems=$((problems + 1)); }

target=''
while (($#)); do
    case "$1" in
        --user) (($# >= 2)) || die "--user needs a user name"; target=$2; shift ;;
        -h | --help) usage; exit 0 ;;
        *) die "unknown option: $1 (see --help)" ;;
    esac
    shift
done
user=${target:-$(default_user)}
unit=$(unit_instance "$user")
conf="$CONF_DIR/$user.conf"
reinstall="re-run the installer"

printf '%sbluetooth-proximity-lock: checking %s%s\n' "$C_BOLD" "$user" "$C_OFF"

step "Installed files"
if [ -x "$BIN_PATH" ]; then
    ok "program: $("$BIN_PATH" --version)"
    # From a clone: the installed copies must be this clone's.
    if [ -f "$HERE/bin/$NAME" ] && ! cmp -s "$HERE/bin/$NAME" "$BIN_PATH"; then
        fail "$BIN_PATH differs from $HERE/bin/$NAME" "$reinstall to update it"
    fi
else
    fail "$BIN_PATH is missing" "$reinstall"
fi
if [ -f "$UNIT_PATH" ]; then
    ok "unit: $UNIT_PATH"
    if [ -f "$HERE/systemd/$NAME@.service" ] && ! cmp -s "$HERE/systemd/$NAME@.service" "$UNIT_PATH"; then
        fail "$UNIT_PATH differs from this copy" "$reinstall to update it"
    fi
else
    fail "$UNIT_PATH is missing" "$reinstall"
fi

step "Configuration"
mac=''
if [ ! -f "$conf" ]; then
    fail "$conf is missing" "$reinstall (or pass --user NAME if you set it up for someone else)"
elif out=$("$BIN_PATH" --check-config --user "$user" --config "$conf" 2>&1); then
    read_config "$conf"
    mac=$CFG_PHONE_MAC
    ok "$conf is valid"
    info "phone $mac; locks after ${CFG_MISSED_PROBES:-3} missed probes and ${CFG_ABSENCE_DELAY:-120} s; probe every ${CFG_PROBE_INTERVAL:-5} s"
    if [ "${CFG_DRY_RUN:-no}" = yes ]; then
        warn "dry run: it only logs \"would lock\" (switch with: install.sh --lock)"
    fi
else
    fail "invalid configuration: $out" "fix it (docs/configuration.md), then: sudo systemctl restart $unit"
fi

step "Service"
if systemctl is-enabled --quiet "$unit" 2>/dev/null; then ok "$unit is enabled"; else fail "$unit is not enabled" "$reinstall"; fi
if systemctl is-active --quiet "$unit"; then
    ok "$unit is running"
    [ "$(systemctl show -P NeedDaemonReload "$unit")" = no ] ||
        fail "the unit file changed on disk since it was loaded" "sudo systemctl daemon-reload && sudo systemctl restart $unit"
    # The daemon reads its program and configuration only at start.
    started=$(systemctl show --timestamp=unix -P ActiveEnterTimestamp "$unit")
    started=${started#@}
    for f in "$BIN_PATH" "$conf"; do
        [ -f "$f" ] && [ -n "$started" ] || continue
        [ "$started" -ge "$(stat -c %Y "$f")" ] ||
            fail "running with an older $f" "sudo systemctl restart $unit"
    done
else
    fail "$unit is not running" "see why: journalctl -u $unit -n 20"
fi

step "Bluetooth"
if command -v l2ping >/dev/null; then ok "l2ping found"; else fail "l2ping is missing" "$reinstall (it installs the BlueZ tools)"; fi
if command -v hcitool >/dev/null; then
    ok "hcitool found: probes start with a name request (no link, no \"connected\" flash)"
else
    info "hcitool not installed: every probe uses l2ping, so the phone may show as connected for a few seconds at each probe"
fi
if systemctl is-active --quiet bluetooth.service; then
    ok "Bluetooth service running"
else
    fail "the Bluetooth service is not running" "sudo systemctl enable --now bluetooth.service"
fi
if timeout 10 bluetoothctl show 2>/dev/null | grep -q $'^\tPowered: yes'; then
    ok "adapter powered on"
else
    fail "no Bluetooth adapter is powered on" "turn Bluetooth on in your system settings"
fi
if [ -n "$mac" ]; then
    if timeout 10 bluetoothctl info "$mac" 2>/dev/null | grep -q $'^\tPaired: yes'; then
        ok "phone $mac is paired"
    else
        fail "phone $mac is not paired with this computer" "pair it again, or re-run the installer to choose another"
    fi
    if [ ${#ROOT_CMD[@]} -eq 0 ] || sudo -n true 2>/dev/null; then
        result=$(as_root "$BIN_PATH" --probe "$mac" 2>&1)
        case "$result" in
            present) ok "the phone answers right now" ;;
            absent) fail "the phone does not answer right now" "is it nearby, with Bluetooth on?" ;;
            *) warn "probe $result" ;;
        esac
    else
        info "live probe skipped (needs root): sudo bash $HERE/verify.sh --user $user"
    fi
fi

step "Desktop session"
display=$(loginctl show-user "$user" -p Display --value 2>/dev/null || true)
if [ -n "$display" ]; then
    type=$(loginctl show-session "$display" -p Type --value 2>/dev/null)
    ok "graphical session $display ($type) found"
    info "locked right now: $(loginctl show-session "$display" -p LockedHint --value 2>/dev/null)"
else
    info "no graphical session for $user right now (probing pauses while they are logged out)"
fi
desktop=${XDG_CURRENT_DESKTOP:-}
case "$desktop" in
    *GNOME*) ok "desktop: $desktop (tested)" ;;
    '') info "desktop: unknown from here (run verify.sh from your desktop session to check it)" ;;
    *) warn "desktop: $desktop is not tested; it must lock on logind's Lock signal (see docs/compatibility.md)" ;;
esac

step "Recent log"
if log=$(journalctl -u "$unit" -n 5 --no-pager -o cat 2>/dev/null) && [ -n "$log" ]; then
    printf '%s\n' "$log" | sed 's/^/    /'
else
    info "not readable as $user: sudo journalctl -u $unit -n 20"
fi

echo
if [ "$problems" -eq 0 ]; then
    printf '%sAll good.%s Test it: walk away with your phone (or turn its Bluetooth off) for longer than the delay.\n' "$C_GREEN" "$C_OFF"
else
    printf '%s%s problem(s) found.%s See docs/troubleshooting.md.\n' "$C_RED" "$problems" "$C_OFF"
fi
[ "$problems" -eq 0 ]
