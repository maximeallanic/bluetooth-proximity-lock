#!/usr/bin/env bash
# Removes bluetooth-proximity-lock: stops the service for a user and deletes their configuration; once no
# user is left, deletes the program, the unit and the helper scripts too. Packages (BlueZ) are left alone.
#
#   uninstall.sh [--user NAME] [--all] [-y|--yes]
#
#   --user NAME   remove it for NAME (default: you)
#   --all         remove it for every user, and the program
#   -y, --yes     do not ask for confirmation
set -euo pipefail

usage() { sed -n '2,/^#   -y/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }

main() {
    local here all=0 target='' users=() user conf unit remaining
    here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
    # shellcheck source=lib/common.sh
    source "$here/lib/common.sh"
    while (($#)); do
        case "$1" in
            --user) (($# >= 2)) || die "--user needs a user name"; target=$2; shift ;;
            --all) all=1 ;;
            -y | --yes) ASSUME_YES=1 ;;
            -h | --help) usage; exit 0 ;;
            *) die "unknown option: $1 (see --help)" ;;
        esac
        shift
    done

    if [ "$all" = 1 ]; then
        for conf in "$CONF_DIR"/*.conf; do
            [ -e "$conf" ] || continue
            user=${conf##*/}
            users+=("${user%.conf}")
        done
    else
        users=("${target:-$(default_user)}")
    fi

    if [ ! -e "$BIN_PATH" ] && [ ! -e "$UNIT_PATH" ] && [ ! -d "$CONF_DIR" ] && [ ! -d "$SHARE_DIR" ]; then
        echo "bluetooth-proximity-lock is not installed: nothing to remove."
        exit 0
    fi
    if [ "$all" = 1 ]; then
        ask_yes_no "Remove bluetooth-proximity-lock for every user (${users[*]:-none configured})?" y || exit 1
    else
        ask_yes_no "Remove bluetooth-proximity-lock for ${users[0]}?" y || exit 1
    fi

    for user in "${users[@]}"; do
        unit=$(unit_instance "$user")
        if [ -e "$UNIT_PATH" ] && [ "$(systemctl is-enabled "$unit" 2>/dev/null || true)" != not-found ]; then
            as_root systemctl disable --now --quiet "$unit" || warn "could not stop $unit"
        fi
        conf="$CONF_DIR/$user.conf"
        if [ -e "$conf" ]; then as_root rm -f -- "$conf"; fi
        ok "removed for $user"
    done

    remaining=0
    for conf in "$CONF_DIR"/*.conf; do [ -e "$conf" ] && remaining=$((remaining + 1)); done
    if [ "$remaining" -gt 0 ]; then
        info "still configured for $remaining other user(s): the program stays (use --all to remove everything)"
        return 0
    fi
    [ ! -e "$UNIT_PATH" ] || as_root rm -f -- "$UNIT_PATH"
    [ ! -e "$BIN_PATH" ] || as_root rm -f -- "$BIN_PATH"
    if [ -d "$CONF_DIR" ]; then as_root rmdir -- "$CONF_DIR" || warn "$CONF_DIR holds other files: left in place"; fi
    if [ -d "$SHARE_DIR" ]; then
        as_root rm -f -- "$SHARE_DIR/uninstall.sh" "$SHARE_DIR/verify.sh" "$SHARE_DIR/lib/common.sh" \
            "$SHARE_DIR/lib/deps.sh" "$SHARE_DIR/lib/phone.sh"
        as_root rmdir -- "$SHARE_DIR/lib" "$SHARE_DIR"
    fi
    as_root systemctl daemon-reload
    ok "program, unit and helper scripts removed"
    info "BlueZ packages and your Bluetooth pairings were not touched."
}

# Everything runs from main, read in full before it starts: this script may delete its own installed copy.
main "$@"
