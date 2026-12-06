#!/usr/bin/env bash
# shellcheck disable=SC2034  # DAEMON, REPO_DIR and SANDBOX_PATH are used by the test files
# Shared helpers for the tests: assertions and a fake Bluetooth + logind layer.
# The fakes are small scripts put first in PATH; every call they receive is appended to $SANDBOX/calls.

TESTS_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_DIR=$(cd "$TESTS_DIR/.." && pwd)
DAEMON="$REPO_DIR/bin/bluetooth-proximity-lock"
failures=0
checks=0

check() {  # check <test> <what> <got> <want>
    checks=$((checks + 1))
    if [ "$3" = "$4" ]; then
        echo "ok   $1: $2"
    else
        echo "FAIL $1: $2 (got '$3', want '$4')"
        failures=$((failures + 1))
    fi
}

check_contains() {  # check_contains <test> <file> <text>
    checks=$((checks + 1))
    if grep -qF -- "$3" "$2"; then
        echo "ok   $1: output mentions '$3'"
    else
        echo "FAIL $1: output does not mention '$3'"
        sed 's/^/     | /' "$2"
        failures=$((failures + 1))
    fi
}

summary() {
    if [ "$failures" -eq 0 ]; then echo "$checks checks passed"; else echo "$failures of $checks checks failed"; fi
    [ "$failures" -eq 0 ]
}

# The sandbox PATH is "$SANDBOX/bin:$SANDBOX/sys": the fakes, then links to the few real tools the daemon and
# the fakes need. Nothing else from the host is reachable, so a host hcitool or loginctl can never leak in.
new_sandbox() {
    SANDBOX=$(mktemp -d)
    mkdir "$SANDBOX/bin" "$SANDBOX/sys"
    : > "$SANDBOX/calls"
    local tool
    for tool in bash cat env grep sed timeout; do
        ln -s "$(command -v "$tool")" "$SANDBOX/sys/$tool"
    done
    SANDBOX_PATH="$SANDBOX/bin:$SANDBOX/sys"
}

drop_sandbox() { rm -rf -- "$SANDBOX"; }

count() { grep -c -- "$1" "$SANDBOX/calls"; }

# Fake hcitool and l2ping. $1 phone:
#   present       hcitool prints a name
#   busy          hcitool prints nothing (controller refuses name requests during a discovery), l2ping answers
#   absent        hcitool prints nothing, l2ping fails with a page timeout ("Host is down")
#   inconclusive  hcitool prints nothing, l2ping fails locally ("Operation already in progress")
# $2: "with-hcitool" (default) or "no-hcitool".
fake_bluetooth() {
    local phone=$1 tools=${2:-with-hcitool}
    if [ "$tools" = with-hcitool ]; then
        cat > "$SANDBOX/bin/hcitool" <<EOF
#!/usr/bin/env bash
echo "hcitool \$*" >> "$SANDBOX/calls"
case "\$1" in
    con) printf 'Connections:\n'; [ -n "\${LINK_EXISTS:-}" ] && echo "	< ACL AA:BB:CC:DD:EE:FF handle 256 state 1 lm CENTRAL" ;;
    name) [ "$phone" = present ] && echo "Test Phone" ;;
esac
exit 0
EOF
    fi
    cat > "$SANDBOX/bin/l2ping" <<EOF
#!/usr/bin/env bash
echo "l2ping \$*" >> "$SANDBOX/calls"
echo "Ping: AA:BB:CC:DD:EE:FF from 00:11:22:33:44:55 (data size 44) ..."
case "$phone" in
    present|busy) echo "44 bytes from AA:BB:CC:DD:EE:FF id 0 time 40.00ms"; exit 0 ;;
    absent) echo "Can't connect: Host is down" >&2; exit 1 ;;
    *) echo "Can't connect: Operation already in progress" >&2; exit 1 ;;
esac
EOF
    chmod +x "$SANDBOX/bin/"*
}

# Fake loginctl for user "tester".
#   $1 user: "graphical" (sessions 1 and 2, graphical session 1), "tty-only" (session 3, no graphical one),
#      "lingering" (known to logind, no session), "logged-out" (show-user fails like for a user without session)
#   $2 LockedHint of session 1 at start: yes or no
#   $3 after lock-session 1: "stays-locked" (LockedHint becomes yes, as GNOME and KDE do) or
#      "unlocked-at-once" (the user unlocks straight away)
fake_logind() {
    local user=$1 locked=$2 after_lock=${3:-stays-locked}
    printf '%s\n' "$locked" > "$SANDBOX/locked"
    cat > "$SANDBOX/bin/loginctl" <<EOF
#!/usr/bin/env bash
echo "loginctl \$*" >> "$SANDBOX/calls"
case "$user:\$*" in
    logged-out:show-user*) echo "Failed to get user: User tester is not logged in or lingering" >&2; exit 1 ;;
    graphical:"show-user tester -p Sessions --value") echo "1 2" ;;
    graphical:"show-user tester -p Display --value") echo 1 ;;
    tty-only:"show-user tester -p Sessions --value") echo 3 ;;
    tty-only:"show-user tester -p Display --value" | lingering:show-user*) echo ;;
    *:"show-session 1 -p LockedHint --value") cat "$SANDBOX/locked" ;;
    *:"lock-session 1") [ "$after_lock" = stays-locked ] && echo yes > "$SANDBOX/locked"; exit 0 ;;
    *:"lock-session 3") exit 0 ;;
    *) echo "unexpected loginctl \$*" >&2; exit 1 ;;
esac
EOF
    chmod +x "$SANDBOX/bin/loginctl"
}

# Fake clock and sleep: the clock advances by STEP seconds at every loop sleep, so ABSENCE_DELAY can be
# tested without waiting; the loop is stopped after LOOPS sleeps.
fake_clock() {
    local interval=$1 loops=$2 step=${3:-60}
    cat > "$SANDBOX/bin/date" <<EOF
#!/usr/bin/env bash
[ "\$1" = +%s ] || PATH=/usr/bin:/bin exec date "\$@"
echo \$((1000000 + $step * \$(grep -c '^loop-sleep' "$SANDBOX/calls")))
EOF
    cat > "$SANDBOX/bin/sleep" <<EOF
#!/usr/bin/env bash
# The interval, and the doubled waits of the back-off (up to 60 s), are the daemon loop's sleep.
case "\$1" in "$interval" | $((interval * 2)) | $((interval * 4)) | $((interval * 8)) | 60)
    echo "sleep \$1" >> "$SANDBOX/calls"
    echo "loop-sleep" >> "$SANDBOX/calls"
    [ "\$(grep -c '^loop-sleep' "$SANDBOX/calls")" -ge $loops ] && kill "\$PPID" ;;
esac
exit 0
EOF
    chmod +x "$SANDBOX/bin/date" "$SANDBOX/bin/sleep"
}

write_config() {  # write_config KEY=VALUE...
    printf '%s\n' "$@" > "$SANDBOX/conf"
}
