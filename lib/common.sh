#!/usr/bin/env bash
# Shared by install.sh, uninstall.sh and verify.sh: messages, questions, paths, privileged commands.
# shellcheck disable=SC2034  # the paths below are used by the scripts that source this file

NAME=bluetooth-proximity-lock
REPO_URL=https://github.com/maximeallanic/bluetooth-proximity-lock
RAW_URL=https://raw.githubusercontent.com/maximeallanic/bluetooth-proximity-lock/main

# BPL_ROOT stages every file under another root (packaging, tests). It is empty on a real install.
ROOT=${BPL_ROOT:-}
BIN_PATH="$ROOT/usr/local/bin/$NAME"
UNIT_DIR="$ROOT/etc/systemd/system"
UNIT_PATH="$UNIT_DIR/$NAME@.service"
CONF_DIR="$ROOT/etc/$NAME"
SHARE_DIR="$ROOT/usr/local/share/$NAME"

# Commands that need root go through as_root. Staging under BPL_ROOT needs no root.
if [ -n "$ROOT" ] || [ "$(id -u)" = 0 ]; then ROOT_CMD=(); else ROOT_CMD=(sudo); fi
as_root() { "${ROOT_CMD[@]}" "$@"; }

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
    C_BOLD=$'\e[1m' C_DIM=$'\e[2m' C_RED=$'\e[31m' C_GREEN=$'\e[32m' C_YELLOW=$'\e[33m' C_OFF=$'\e[0m'
else
    C_BOLD='' C_DIM='' C_RED='' C_GREEN='' C_YELLOW='' C_OFF=''
fi

step() { printf '\n%s==> %s%s\n' "$C_BOLD" "$*" "$C_OFF"; }
info() { printf '    %s\n' "$*"; }
ok() { printf '  %s✓%s %s\n' "$C_GREEN" "$C_OFF" "$*"; }
warn() { printf '  %s!%s %s\n' "$C_YELLOW" "$C_OFF" "$*" >&2; }
bad() { printf '  %s✗%s %s\n' "$C_RED" "$C_OFF" "$*"; }
die() { printf '%serror:%s %s\n' "$C_RED" "$C_OFF" "$*" >&2; exit 1; }

# Questions are read from the terminal, not from stdin: under `curl ... | bash` stdin is the script itself.
# ASSUME_YES=1 answers every question with its default; without a terminal, a question is an error.
ASSUME_YES=${ASSUME_YES:-0}
have_tty() { [ -r /dev/tty ] && { : < /dev/tty; } 2>/dev/null; }

# ask_yes_no QUESTION DEFAULT(y|n): status 0 for yes.
ask_yes_no() {
    local question=$1 default=$2 hint answer
    if [ "$default" = y ]; then hint='[Y/n]'; else hint='[y/N]'; fi
    if [ "$ASSUME_YES" = 1 ]; then answer=$default
    elif have_tty; then
        printf '%s %s ' "$question" "$hint" > /dev/tty
        IFS= read -r answer < /dev/tty || answer=''
    else
        die "no terminal to ask \"$question\": run it from a terminal, or pass --yes"
    fi
    case "${answer:-$default}" in [Yy]*) return 0 ;; *) return 1 ;; esac
}

# ask_choice PROMPT COUNT: prints the chosen number (1..COUNT).
ask_choice() {
    local prompt=$1 count=$2 answer
    have_tty || die "no terminal to choose from: pass --phone XX:XX:XX:XX:XX:XX"
    while true; do
        printf '%s [1-%s] ' "$prompt" "$count" > /dev/tty
        IFS= read -r answer < /dev/tty || die "no answer"
        if [[ $answer =~ ^[0-9]+$ ]] && [ "$answer" -ge 1 ] && [ "$answer" -le "$count" ]; then
            echo "$answer"
            return 0
        fi
    done
}

valid_mac() { [[ $1 =~ ^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$ ]]; }

# The user whose session is protected: --user, else the one running the script (also under sudo).
default_user() {
    if [ "$(id -u)" = 0 ] && [ -n "${SUDO_USER:-}" ]; then echo "$SUDO_USER"; else id -un; fi
}

check_user() {
    [[ $1 =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*$ ]] || die "not a user name: $1"
    [ "$1" != root ] || die "the protected user cannot be root: run as yourself, or pass --user NAME"
    id -u -- "$1" >/dev/null 2>&1 || die "no such user: $1"
}

unit_instance() { echo "$NAME@$1.service"; }

# Reads KEY=VALUE pairs of an existing configuration into CFG_<KEY> variables (data only, never sourced).
read_config() {
    local file=$1 line key
    CFG_PHONE_MAC='' CFG_ABSENCE_DELAY='' CFG_MISSED_PROBES='' CFG_PROBE_INTERVAL='' CFG_DRY_RUN=''
    [ -r "$file" ] || return 1
    while IFS= read -r line || [ -n "$line" ]; do
        key=${line%%=*}
        case "$key" in
            PHONE_MAC | ABSENCE_DELAY | MISSED_PROBES | PROBE_INTERVAL | DRY_RUN) printf -v "CFG_$key" '%s' "${line#*=}" ;;
        esac
    done < "$file"
}
