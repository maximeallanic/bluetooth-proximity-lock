#!/usr/bin/env bash
# Runs the real daemon (bin/bluetooth-proximity-lock) against fake hcitool/l2ping/loginctl, dry run, to show the log lines.
set -uo pipefail
REPO=$1
source "$REPO/tests/lib.sh"
say() { printf '\033[1;34m==>\033[0m \033[1m%s\033[0m\n' "$1"; sleep 1.2; }
run() {  # phone loops
    new_sandbox
    fake_bluetooth "$1"; fake_logind graphical no
    fake_clock 5 "$2" 60
    write_config "PHONE_MAC=AA:BB:CC:DD:EE:FF" "ABSENCE_DELAY=120" "MISSED_PROBES=3" "PROBE_INTERVAL=5" "DRY_RUN=yes"
    (PATH="$SANDBOX_PATH" timeout 20 bash "$DAEMON" --user tester --config "$SANDBOX/conf" >"$SANDBOX/out" 2>&1 || true) 2>/dev/null
    cat "$SANDBOX/out" | while IFS= read -r l; do printf '%s\n' "$l"; sleep 0.4; done
    grep -E '^(hcitool name|l2ping|loginctl lock)' "$SANDBOX/calls" | while IFS= read -r l; do printf '\033[2m  fake tool call: %s\033[0m\n' "$l"; sleep 0.4; done
    echo
    drop_sandbox
}
echo '# Demo with fake hcitool, l2ping and loginctl: the real daemon, dry run, nothing is locked'; sleep 1.5
say 'Phone in your pocket: every probe finds it'
run present 3
say 'You walk away: the phone no longer answers'
run absent 5
