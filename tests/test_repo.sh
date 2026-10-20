#!/usr/bin/env bash
# Repository rules: no file over 500 lines, and no real Bluetooth address anywhere (only the documented
# placeholders), so that nobody's phone ends up in a commit.
set -uo pipefail
# shellcheck source=tests/lib.sh
source "$(dirname "$0")/lib.sh"
cd "$REPO_DIR" || exit 1

files=()
while IFS= read -r -d '' f; do files+=("$f"); done < <(find . -path ./.git -prune -o -path ./dist -prune -o -type f -print0)

long=$(for f in "${files[@]}"; do n=$(wc -l < "$f"); [ "$n" -le 500 ] || echo "$f ($n lines)"; done)
check file_sizes "files over 500 lines" "${long:-none}" none

# Placeholders: 00:11:22:33:44:xx, 00:11:22:33:44:55, AA:BB:CC:DD:EE:FF, 00:AA:BB:CC:DD:EE.
macs=$(grep -EIoh '\b([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}\b' "${files[@]}" | sort -u |
    grep -Evi '^(00:11:22:33:44:[0-9a-f]{2}|aa:bb:cc:dd:ee:ff|00:aa:bb:cc:dd:ee)$' | tr '\n' ' ')
check no_real_bluetooth_address "addresses other than placeholders" "${macs:-none}" none

summary
