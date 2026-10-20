#!/usr/bin/env bash
# Command line and configuration tests of the daemon: exit statuses the unit relies on, one-shot probe.
set -uo pipefail
# shellcheck source=tests/lib.sh
source "$(dirname "$0")/lib.sh"

# status_of <args...>: runs the daemon in the sandbox, leaves its output in $SANDBOX/out, prints the status.
status_of() {
    PATH="$SANDBOX_PATH" bash "$DAEMON" "$@" > "$SANDBOX/out" 2>&1
    echo $?
}

new_sandbox
fake_bluetooth present
fake_logind graphical no

t=valid_config
write_config "# comment" "" PHONE_MAC=aa:bb:cc:dd:ee:ff ABSENCE_DELAY=60 MISSED_PROBES=2 PROBE_INTERVAL=4 DRY_RUN=yes
check $t "status" "$(status_of --check-config --user tester --config "$SANDBOX/conf")" 0
check_contains $t "$SANDBOX/out" "dry run: yes"

t=defaults_apply
write_config PHONE_MAC=AA:BB:CC:DD:EE:FF
check $t "status" "$(status_of --check-config --user tester --config "$SANDBOX/conf")" 0

# shellcheck disable=SC2016  # the last value is a command substitution that must never run
for bad in "PHONE_MAC=AA:BB:CC:DD:EE" "PHONE_MAC=" "ABSENCE_DELAY=-1" "MISSED_PROBES=0" "PROBE_INTERVAL=1.5" \
    "DRY_RUN=true" "UNKNOWN=1" "PHONE_MAC" 'PHONE_MAC=$(touch '"$SANDBOX"'/pwned)'; do
    t=invalid_config_is_EX_CONFIG
    if [[ $bad == PHONE_MAC=* ]]; then write_config "$bad"; else write_config PHONE_MAC=AA:BB:CC:DD:EE:FF "$bad"; fi
    check $t "status for '$bad'" "$(status_of --check-config --user tester --config "$SANDBOX/conf")" 78
done
check config_is_never_executed "command substitution ran" "$([ -e "$SANDBOX/pwned" ] && echo yes || echo no)" no

t=missing_config_is_EX_CONFIG
check $t "status" "$(status_of --user tester --config "$SANDBOX/nowhere.conf")" 78
check_contains $t "$SANDBOX/out" "unreadable or missing"

t=usage_errors_are_EX_USAGE
check $t "no --user" "$(status_of --config "$SANDBOX/conf")" 64
check $t "bad user name" "$(status_of --user '../etc' --config "$SANDBOX/conf")" 64
check $t "unknown option" "$(status_of --frobnicate)" 64
check $t "bad probe address" "$(status_of --probe nope)" 64

t=default_config_path_follows_the_user
check $t "status" "$(status_of --check-config --user tester)" 78
check_contains $t "$SANDBOX/out" "/etc/bluetooth-proximity-lock/tester.conf"

t=probe_once
check $t "present status" "$(status_of --probe AA:BB:CC:DD:EE:FF)" 0
check_contains $t "$SANDBOX/out" "present"
fake_bluetooth absent
check $t "absent status" "$(status_of --probe AA:BB:CC:DD:EE:FF)" 1
check_contains $t "$SANDBOX/out" "absent"
fake_bluetooth inconclusive
check $t "inconclusive status" "$(status_of --probe AA:BB:CC:DD:EE:FF)" 2
check_contains $t "$SANDBOX/out" "inconclusive: Can't connect: Operation already in progress"

t=missing_l2ping_is_EX_UNAVAILABLE
rm "$SANDBOX/bin/l2ping"
write_config PHONE_MAC=AA:BB:CC:DD:EE:FF
check $t "status" "$(status_of --user tester --config "$SANDBOX/conf")" 69
check_contains $t "$SANDBOX/out" "required command not found: l2ping"

t=version
check $t "status" "$(status_of --version)" 0
check_contains $t "$SANDBOX/out" "bluetooth-proximity-lock "
drop_sandbox

# The unit must exclude from restarts exactly the statuses a restart cannot fix.
t=unit_matches_exit_statuses
check $t "RestartPreventExitStatus" \
    "$(sed -n 's/^RestartPreventExitStatus=//p' "$REPO_DIR/systemd/bluetooth-proximity-lock@.service")" "64 69 78"

summary
