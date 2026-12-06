#!/usr/bin/env bash
# Probe state machine tests: the real daemon against a fake hcitool, l2ping, loginctl, clock and sleep.
set -uo pipefail
# shellcheck source=tests/lib.sh
source "$(dirname "$0")/lib.sh"

INTERVAL=7   # loop sleep; tells the loop apart from any other sleep

# run <phone> <user> <LockedHint at start> [after-lock] [tools]
# Environment: LOOPS (default 3), DELAY (ABSENCE_DELAY, default 0), MISSES (MISSED_PROBES, default 1), DRY (no).
run() {
    new_sandbox
    fake_bluetooth "$1" "${5:-with-hcitool}"
    fake_logind "$2" "$3" "${4:-stays-locked}"
    fake_clock "$INTERVAL" "${LOOPS:-3}"
    write_config "PHONE_MAC=AA:BB:CC:DD:EE:FF" "ABSENCE_DELAY=${DELAY:-0}" "MISSED_PROBES=${MISSES:-1}" \
        "PROBE_INTERVAL=$INTERVAL" "DRY_RUN=${DRY:-no}"
    # The subshell absorbs the "Terminated" notice when the fake sleep stops the daemon ("|| true" keeps
    # bash from exec-ing timeout in place of the subshell, which would hand the signal to this shell).
    (PATH="$SANDBOX_PATH" timeout 20 bash "$DAEMON" --user tester --config "$SANDBOX/conf" \
        > "$SANDBOX/out" 2>&1 || true) 2>/dev/null
}

t=locked_session_is_not_probed
run present graphical yes
check $t "Bluetooth probes" "$(count '^hcitool name')" 0
check $t "lock requests" "$(count '^loginctl lock-session')" 0
drop_sandbox

# A name answer is enough: no l2ping, hence no ACL link that the desktop would show as "connected".
t=unlocked_session_is_probed_each_loop
run present graphical no
check $t "name requests" "$(count '^hcitool name AA:BB:CC:DD:EE:FF')" 3
check $t "l2ping" "$(count '^l2ping')" 0
check $t "lock requests" "$(count '^loginctl lock-session')" 0
drop_sandbox

# The controller refuses name requests while another program runs a discovery: the phone is still
# there, l2ping proves it, so this must never lock.
t=refused_name_request_is_not_absence
run busy graphical no
check $t "l2ping" "$(count '^l2ping')" 3
check $t "lock requests" "$(count '^loginctl lock-session')" 0
drop_sandbox

# The link the l2ping probe creates is torn down at once (bluetoothd would connect audio profiles 2 s later): one
# disconnect per probe, for the probed phone only.
t=probe_link_is_torn_down
run busy graphical no
check $t "disconnects" "$(count '^hcitool dc AA:BB:CC:DD:EE:FF$')" 3
drop_sandbox
run absent graphical no
check $t "disconnects on an absence" "$(count '^hcitool dc AA:BB:CC:DD:EE:FF$')" 1
drop_sandbox
# A link somebody else holds (tethering, file transfer) is never cut by the probe.
t=foreign_link_is_left_alone
LINK_EXISTS=1 run busy graphical no
check $t "disconnects" "$(count '^hcitool dc')" 0
check $t "l2ping" "$(count '^l2ping')" 3
drop_sandbox
# A name answer leaves no link: nothing to tear down.
t=name_answer_leaves_no_link
run present graphical no
check $t "disconnects" "$(count '^hcitool dc')" 0
drop_sandbox

# Consecutive inconclusive probes back off (14, 28, 56, then the cap), a conclusive one keeps the interval.
t=inconclusive_probes_back_off
LOOPS=6 run inconclusive graphical no
check $t "waits" "$(grep '^sleep ' "$SANDBOX/calls" | awk '{print $2}' | tr '\n' ' ')" "14 28 56 60 60 60 "
drop_sandbox
t=conclusive_probe_keeps_interval
run present graphical no
check $t "waits" "$(grep '^sleep ' "$SANDBOX/calls" | awk '{print $2}' | sort -u | tr '\n' ' ')" "7 "
drop_sandbox

# A local l2ping error says nothing about the phone: it must not count as an absence, and is logged once.
t=local_error_is_not_absence
run inconclusive graphical no
check $t "lock requests" "$(count '^loginctl lock-session')" 0
check $t "log lines" "$(grep -c 'inconclusive probe' "$SANDBOX/out")" 1
check_contains $t "$SANDBOX/out" "Operation already in progress"
drop_sandbox

# First loop: name request and l2ping both fail, then the lock (ABSENCE_DELAY=0, MISSED_PROBES=1).
# The two following loops find the session locked and do not probe.
t=absent_phone_locks_once_then_stops_probing
run absent graphical no
check $t "lock requests" "$(count '^loginctl lock-session 1$')" 1
check $t "name requests" "$(count '^hcitool name')" 1
drop_sandbox

# Unlocking by hand while the phone is still away must not be undone: one lock per absence.
t=manual_unlock_is_not_overridden
run absent graphical no unlocked-at-once
check $t "lock requests" "$(count '^loginctl lock-session 1$')" 1
check $t "name requests" "$(count '^hcitool name')" 3
drop_sandbox

# MISSED_PROBES consecutive absences are required: two misses out of three do not lock...
t=needs_consecutive_misses
LOOPS=2 MISSES=3 run absent graphical no
check $t "lock requests after 2 misses" "$(count '^loginctl lock-session')" 0
drop_sandbox
# ...the third one does.
LOOPS=3 MISSES=3 run absent graphical no
check $t "lock requests after 3 misses" "$(count '^loginctl lock-session 1$')" 1
drop_sandbox

# ABSENCE_DELAY is measured on the clock: absent at t=0, 60, 120 s; 120 locks at the third probe only.
t=needs_delay
LOOPS=2 DELAY=120 run absent graphical no
check $t "lock requests after 60 s" "$(count '^loginctl lock-session')" 0
drop_sandbox
LOOPS=3 DELAY=120 run absent graphical no
check $t "lock requests after 120 s" "$(count '^loginctl lock-session 1$')" 1
drop_sandbox

# The phone coming back resets the count: absent, present, absent never reaches MISSED_PROBES=2.
t=presence_resets_the_count
new_sandbox
fake_logind graphical no
fake_clock "$INTERVAL" 3
cat > "$SANDBOX/bin/hcitool" <<EOF
#!/usr/bin/env bash
echo "hcitool \$*" >> "$SANDBOX/calls"
case "\$1" in name) [ "\$(grep -c '^hcitool name' "$SANDBOX/calls")" = 2 ] && echo "Test Phone" ;; esac
exit 0
EOF
cat > "$SANDBOX/bin/l2ping" <<'EOF'
#!/usr/bin/env bash
echo "Can't connect: Host is down" >&2; exit 1
EOF
chmod +x "$SANDBOX/bin/"*
write_config PHONE_MAC=AA:BB:CC:DD:EE:FF ABSENCE_DELAY=0 MISSED_PROBES=2 PROBE_INTERVAL=$INTERVAL DRY_RUN=no
(PATH="$SANDBOX_PATH" timeout 20 bash "$DAEMON" --user tester --config "$SANDBOX/conf" \
    > "$SANDBOX/out" 2>&1 || true) 2>/dev/null
check $t "lock requests" "$(count '^loginctl lock-session')" 0
check_contains $t "$SANDBOX/out" "phone present again"
drop_sandbox

# Dry run: the decision is logged, nothing is locked.
t=dry_run_never_locks
DRY=yes run absent graphical no
check $t "lock requests" "$(count '^loginctl lock-session')" 0
check $t "would-lock lines (once per absence)" "$(grep -c 'would lock (dry run)' "$SANDBOX/out")" 1
drop_sandbox

# Without hcitool (deprecated, separate package on Fedora and Arch) every probe is an l2ping.
t=works_without_hcitool
run present graphical no stays-locked no-hcitool
check $t "l2ping" "$(count '^l2ping')" 3
check_contains $t "$SANDBOX/out" "l2ping only (hcitool not installed)"
drop_sandbox
run absent graphical no stays-locked no-hcitool
check $t "lock requests" "$(count '^loginctl lock-session 1$')" 1
drop_sandbox

# A logged-out user has nothing to lock: no probing, and never another user's session.
t=logged_out_user_is_not_probed
run absent logged-out no
check $t "Bluetooth probes" "$(count '^hcitool\|^l2ping')" 0
check $t "lock requests" "$(count '^loginctl lock')" 0
check $t "log lines" "$(grep -c 'has no session: probing paused' "$SANDBOX/out")" 1
drop_sandbox
run absent lingering no
check $t "probes while only lingering" "$(count '^hcitool\|^l2ping')" 0
drop_sandbox

# Without a graphical session, each of the user's own sessions is locked.
t=no_graphical_session_locks_each_user_session
LOOPS=1 run absent tty-only no
check $t "lock-session 3" "$(count '^loginctl lock-session 3$')" 1
check $t "lock-sessions (every user)" "$(count '^loginctl lock-sessions')" 0
drop_sandbox

# Only the user's own graphical session is locked, never every session on the machine.
t=locks_only_the_user_session
run absent graphical no
check $t "lock-sessions requests" "$(count '^loginctl lock-sessions')" 0
check $t "lock-session 2 (not graphical)" "$(count '^loginctl lock-session 2$')" 0
drop_sandbox

summary
