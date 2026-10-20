#!/usr/bin/env bash
# Runs every test file; exit status 0 when all pass. Needs bash, coreutils, curl, tar, gzip; no Bluetooth,
# no root, no running systemd (systemd-analyze, when installed, also checks the unit).
set -uo pipefail
cd "$(dirname "$0")" || exit 1
status=0
for test in test_repo.sh test_daemon.sh test_cli.sh test_install.sh test_bootstrap.sh test_unit.sh; do
    echo "== $test"
    bash "$test" || status=1
done
if [ "$status" -eq 0 ]; then echo "== all test files passed"; else echo "== some tests failed"; fi
exit "$status"
