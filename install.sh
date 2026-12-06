#!/usr/bin/env bash
# bluetooth-proximity-lock installer: locks your desktop session when your phone moves away (Bluetooth).
# Run it as yourself; it asks for sudo to install the system service. Idempotent: re-run it to change settings.
#
#   curl -fsSL https://raw.githubusercontent.com/maximeallanic/bluetooth-proximity-lock/main/install.sh | bash
#   ./install.sh [options]                      (from a clone or an extracted release)
#
# Options:
#   --phone MAC           use this paired device instead of asking (any class, e.g. a watch)
#   --user NAME           protect NAME's session (default: you)
#   --dry-run             only log "would lock", never lock (the default for a first install)
#   --lock                really lock (switch an installed dry run to real locking)
#   --delay SECONDS       minimum absence before locking (default 120)
#   --misses N            consecutive unanswered probes before locking (default 3)
#   --interval SECONDS    time between probes (default 5)
#   --no-name-requests    do not install the optional hcitool (every probe then uses l2ping)
#   --no-install-deps     never run the package manager; print what is missing instead
#   --force               install even if the phone does not answer right now
#   -y, --yes             accept the defaults without asking
#   --uninstall           remove it (same as uninstall.sh; takes --user, --all, --yes)
#   --version, -h, --help
#
# Under `curl | bash`, pass options with: curl ... | bash -s -- --lock
set -euo pipefail

# Release this script installs when run through a pipe. Written by scripts/release.sh --pin, never by hand.
RELEASE_VERSION="0.1.0"
RELEASE_SHA256="278d2c64db7970f9c12e9f602eaadefa5995cc875a2fc03418376b2fb085812f"

# --- Bootstrap (curl | bash): download the pinned release, check it, run its installer ---------------------
bootstrap() {
    local base=${BPL_RELEASE_BASE_URL:-https://github.com/maximeallanic/bluetooth-proximity-lock/releases/download}
    local file work status
    if [ -z "$RELEASE_VERSION" ] || [ -z "$RELEASE_SHA256" ]; then
        cat >&2 <<'EOF'
error: no release of bluetooth-proximity-lock has been published yet, so there is nothing pinned to download.
Install from a clone instead:
    git clone https://github.com/maximeallanic/bluetooth-proximity-lock.git
    cd bluetooth-proximity-lock && ./install.sh
EOF
        exit 1
    fi
    for cmd in curl tar sha256sum; do
        command -v "$cmd" >/dev/null || { echo "error: $cmd is required to download the release" >&2; exit 1; }
    done
    file="bluetooth-proximity-lock-$RELEASE_VERSION.tar.gz"
    work=$(mktemp -d)
    echo "Downloading bluetooth-proximity-lock $RELEASE_VERSION..."
    if ! curl -fsSL --proto '=https,file' -o "$work/$file" "$base/v$RELEASE_VERSION/$file"; then
        rm -rf -- "$work"
        echo "error: could not download $base/v$RELEASE_VERSION/$file" >&2
        exit 1
    fi
    if ! echo "$RELEASE_SHA256  $work/$file" | sha256sum -c --quiet - >/dev/null 2>&1; then
        rm -rf -- "$work"
        echo "error: the downloaded release does not match its pinned SHA-256: refusing to run it" >&2
        exit 1
    fi
    tar -xzf "$work/$file" -C "$work"
    status=0
    bash "$work/bluetooth-proximity-lock-$RELEASE_VERSION/install.sh" "$@" || status=$?
    rm -rf -- "$work"
    exit "$status"
}

# --- Installer -------------------------------------------------------------------------------------------
usage() { sed -n '2,/^# Under/p' "$SRC/install.sh" | sed 's/^# \{0,1\}//'; }

parse_args() {
    PHONE='' TARGET_USER='' MODE='' DELAY='' MISSES='' INTERVAL='' NAME_REQUESTS=1 INSTALL_DEPS=1 FORCE=0
    while (($#)); do
        case "$1" in
            --phone) (($# >= 2)) || die "--phone needs a Bluetooth address"; PHONE=$2; shift ;;
            --user) (($# >= 2)) || die "--user needs a user name"; TARGET_USER=$2; shift ;;
            --dry-run) MODE=yes ;;
            --lock) MODE=no ;;
            --delay) (($# >= 2)) && [[ $2 =~ ^[0-9]+$ ]] || die "--delay needs a number of seconds"; DELAY=$2; shift ;;
            --misses) (($# >= 2)) && [[ $2 =~ ^[1-9][0-9]*$ ]] || die "--misses needs a positive number"; MISSES=$2; shift ;;
            --interval) (($# >= 2)) && [[ $2 =~ ^[1-9][0-9]*$ ]] || die "--interval needs a positive number of seconds"; INTERVAL=$2; shift ;;
            --no-name-requests) NAME_REQUESTS=0 ;;
            --no-install-deps) INSTALL_DEPS=0 ;;
            --force) FORCE=1 ;;
            -y | --yes) ASSUME_YES=1 ;;
            --uninstall) shift; exec bash "$SRC/uninstall.sh" "$@" ;;
            --version) "$SRC/bin/$NAME" --version; exit 0 ;;
            -h | --help) usage; exit 0 ;;
            *) die "unknown option: $1 (see --help)" ;;
        esac
        shift
    done
}

preflight() {
    step "Checking this computer"
    [ "$(uname -s)" = Linux ] || die "Linux only"
    [ -d "$ROOT/run/systemd/system" ] || die "systemd is not running: this tool needs systemd and logind"
    if [ -z "$TARGET_USER" ]; then
        [ "$(id -u)" != 0 ] || [ -n "${SUDO_USER:-}" ] || die "run it as the user to protect, not as root (or pass --user NAME)"
        TARGET_USER=$(default_user)
    fi
    check_user "$TARGET_USER"
    ok "protecting the session of $TARGET_USER"
    if [ ${#ROOT_CMD[@]} -gt 0 ]; then
        command -v sudo >/dev/null || die "sudo is required to install the system service"
    fi
    ensure_dependencies "$NAME_REQUESTS"
    systemctl is-active --quiet bluetooth.service ||
        die "the Bluetooth service is not running. Start it with: sudo systemctl enable --now bluetooth.service (Arch: install the bluez package first)"
    bluetooth_ready || die "no Bluetooth adapter is powered on. Turn Bluetooth on in your system settings, then re-run."
    ok "Bluetooth is on"
}

choose_phone() {
    step "Choosing your phone"
    local conf="$CONF_DIR/$TARGET_USER.conf"
    read_config "$conf" || true
    if [ -z "$PHONE" ] && [ -n "$CFG_PHONE_MAC" ]; then
        PHONE=$CFG_PHONE_MAC
        info "keeping the configured device $PHONE (pass --phone to change it)"
    fi
    pick_phone "$PHONE"
    ok "phone: $PHONE_NAME ($PHONE_MAC)"
}

choose_settings() {
    DELAY=${DELAY:-${CFG_ABSENCE_DELAY:-120}}
    MISSES=${MISSES:-${CFG_MISSED_PROBES:-3}}
    INTERVAL=${INTERVAL:-${CFG_PROBE_INTERVAL:-5}}
    if [ -z "$MODE" ]; then
        if [ -n "$CFG_DRY_RUN" ]; then
            MODE=$CFG_DRY_RUN
        else
            info "A dry run logs \"would lock\" instead of locking, so you can check it on your own desk first."
            if ask_yes_no "Start with a dry run (recommended)?" y; then MODE=yes; else MODE=no; fi
        fi
    fi
}

# The phone must answer now, otherwise the service would lock the session right after starting.
check_phone_answers() {
    step "Checking that $PHONE_NAME answers"
    local out status=0
    out=$(as_root "$SRC/bin/$NAME" --probe "$PHONE_MAC") || status=$?
    case $status in
        0) ok "it answers" ;;
        1)
            if [ "$FORCE" = 1 ]; then warn "it does not answer; installing anyway (--force)"; return 0; fi
            die "$PHONE_NAME does not answer. Keep it nearby with Bluetooth on, then re-run (or pass --force)."
            ;;
        2) warn "the probe was inconclusive ($out); a local Bluetooth hiccup, not a missing phone. Continuing." ;;
        *) die "the probe failed (status $status): $out" ;;
    esac
}

config_text() {
    cat <<EOF
# bluetooth-proximity-lock configuration for $TARGET_USER. Written by install.sh.
# Every key: $REPO_URL/blob/main/docs/configuration.md
# Read at service start: after editing, run  sudo systemctl restart $(unit_instance "$TARGET_USER")

# Bluetooth address of the phone (it must be paired with this computer).
PHONE_MAC=$PHONE_MAC
# Lock only after the phone has been away for at least this many seconds...
ABSENCE_DELAY=$DELAY
# ...and after this many consecutive probes proved it absent.
MISSED_PROBES=$MISSES
# Seconds between two probes.
PROBE_INTERVAL=$INTERVAL
# yes: only log "would lock", never lock. no: lock.
DRY_RUN=$MODE
EOF
}

install_files() {
    step "Installing (sudo)"
    local tmp
    tmp=$(mktemp)
    config_text > "$tmp"
    as_root install -D -m 755 "$SRC/bin/$NAME" "$BIN_PATH"
    as_root install -D -m 644 "$SRC/systemd/$NAME@.service" "$UNIT_PATH"
    as_root install -d -m 755 "$CONF_DIR"
    as_root install -m 644 "$tmp" "$CONF_DIR/$TARGET_USER.conf"
    rm -f -- "$tmp"
    as_root "$BIN_PATH" --check-config --user "$TARGET_USER" --config "$CONF_DIR/$TARGET_USER.conf" >/dev/null
    as_root install -d -m 755 "$SHARE_DIR" "$SHARE_DIR/lib"
    as_root install -m 755 "$SRC/uninstall.sh" "$SRC/verify.sh" "$SHARE_DIR/"
    as_root install -m 644 "$SRC/lib/common.sh" "$SRC/lib/deps.sh" "$SRC/lib/phone.sh" "$SHARE_DIR/lib/"
    ok "$BIN_PATH"
    ok "$UNIT_PATH"
    ok "$CONF_DIR/$TARGET_USER.conf"
    ok "$SHARE_DIR/ (verify.sh, uninstall.sh)"
}

start_service() {
    step "Starting the service"
    local unit
    unit=$(unit_instance "$TARGET_USER")
    as_root systemctl daemon-reload
    as_root systemctl enable --quiet "$unit"
    # The daemon reads its configuration only at start: restart so new settings take effect.
    as_root systemctl restart "$unit"
    as_root systemctl is-active --quiet "$unit" || die "$unit did not start; see: sudo journalctl -u $unit"
    ok "$unit is running"
}

summary() {
    local unit
    unit=$(unit_instance "$TARGET_USER")
    step "Done"
    if [ "$MODE" = yes ]; then
        info "${C_BOLD}Dry run:${C_OFF} it logs what it would do and never locks. Try it: watch the log, then walk away"
        info "with $PHONE_NAME (or turn its Bluetooth off) for $DELAY s:"
        info "    journalctl -fu $unit"
        info "You should see \"would lock\". When you are happy, switch to real locking:"
        info "    curl -fsSL $RAW_URL/install.sh | bash -s -- --lock     (or ./install.sh --lock)"
    else
        info "It locks your session when $PHONE_NAME has been away for $DELAY s and $MISSES probes. It never unlocks."
        info "Log: journalctl -fu $unit"
    fi
    info "Check:     bash $SHARE_DIR/verify.sh"
    info "Remove:    bash $SHARE_DIR/uninstall.sh"
}

main() {
    # shellcheck source=lib/common.sh
    source "$SRC/lib/common.sh"
    # shellcheck source=lib/deps.sh
    source "$SRC/lib/deps.sh"
    # shellcheck source=lib/phone.sh
    source "$SRC/lib/phone.sh"
    parse_args "$@"
    printf '%sbluetooth-proximity-lock %s%s\n' "$C_BOLD" "$("$SRC/bin/$NAME" --version | cut -d' ' -f2)" "$C_OFF"
    preflight
    choose_phone
    choose_settings
    check_phone_answers
    install_files
    start_service
    summary
}

# A regular file next to bin/ and lib/ is a clone or an extracted release; anything else (stdin) is a pipe.
SRC=''
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
    SRC=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
    [ -f "$SRC/bin/bluetooth-proximity-lock" ] && [ -f "$SRC/lib/common.sh" ] || SRC=''
fi
if [ -n "$SRC" ]; then main "$@"; else bootstrap "$@"; fi
