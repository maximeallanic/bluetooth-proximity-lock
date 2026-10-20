#!/usr/bin/env bash
# The systemd unit parses cleanly: systemd-analyze verify against a staged root, where any warning about
# the unit (unknown key, bad value, missing program) is a failure. Skipped when systemd-analyze is absent.
set -uo pipefail
# shellcheck source=tests/lib.sh
source "$(dirname "$0")/lib.sh"

if ! command -v systemd-analyze >/dev/null; then
    echo "skip unit_verifies: systemd-analyze not installed"
    exit 0
fi
new_sandbox
stage="$SANDBOX/root"
install -D -m 755 "$DAEMON" "$stage/usr/local/bin/bluetooth-proximity-lock"
install -D -m 644 "$REPO_DIR/systemd/bluetooth-proximity-lock@.service" \
    "$stage/etc/systemd/system/bluetooth-proximity-lock@.service"
# The unit's default dependencies (sysinit.target...) must resolve inside the staged root as well.
for dir in /usr/lib/systemd/system /lib/systemd/system; do
    if [ -d "$dir" ]; then mkdir -p "$stage/usr/lib/systemd" && cp -r "$dir" "$stage/usr/lib/systemd/" && break; fi
done
systemd-analyze verify --man=no --root="$stage" bluetooth-proximity-lock@tester.service > "$SANDBOX/out" 2>&1
check unit_verifies "status" "$?" 0
check unit_verifies "messages about the unit" "$(grep -c 'bluetooth-proximity-lock' "$SANDBOX/out")" 0
grep 'bluetooth-proximity-lock' "$SANDBOX/out" | sed 's/^/     | /'
drop_sandbox
summary
