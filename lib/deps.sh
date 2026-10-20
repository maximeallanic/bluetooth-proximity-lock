#!/usr/bin/env bash
# Distribution detection and the packages that provide each command.
#
# Where the BlueZ tools live (checked against the distributions' package file lists, October 2026):
#   Debian, Ubuntu: bluez ships bluetoothctl, l2ping and hcitool (built with the deprecated tools).
#   Fedora:         bluetoothctl in bluez, l2ping in bluez-libs-devel, hcitool in bluez-deprecated.
#   Arch:           bluetoothctl and l2ping in bluez-utils, hcitool in bluez-deprecated-tools.
# hcitool is deprecated upstream and has no maintained replacement for a name request without a link
# (bluetoothctl and btmgmt cannot send one). It is optional: without it the daemon probes with l2ping only.

# Prints debian, fedora, arch or unknown, from os-release ID then ID_LIKE.
distro_family() {
    local file id
    for file in "$ROOT/etc/os-release" "$ROOT/usr/lib/os-release"; do
        [ -r "$file" ] || continue
        for id in $(sed -n 's/^ID=//p; s/^ID_LIKE=//p' "$file" | tr -d '"'); do
            case "$id" in
                debian | ubuntu) echo debian; return ;;
                fedora | rhel | centos) echo fedora; return ;;
                arch) echo arch; return ;;
            esac
        done
        break
    done
    echo unknown
}

# package_for FAMILY COMMAND: prints the package providing COMMAND, empty when unknown.
package_for() {
    case "$1:$2" in
        debian:bluetoothctl | debian:l2ping | debian:hcitool) echo bluez ;;
        fedora:bluetoothctl) echo bluez ;;
        fedora:l2ping) echo bluez-libs-devel ;;
        fedora:hcitool) echo bluez-deprecated ;;
        arch:bluetoothctl | arch:l2ping) echo bluez-utils ;;
        arch:hcitool) echo bluez-deprecated-tools ;;
        *:loginctl | *:systemctl) echo systemd ;;
        *:timeout | *:sha256sum) echo coreutils ;;
    esac
}

# install_command FAMILY PACKAGE...: prints the command line that installs the packages.
install_command() {
    local family=$1
    shift
    case "$family" in
        debian) echo "apt-get install -y $*" ;;
        fedora) echo "dnf install -y $*" ;;
        arch) echo "pacman -S --needed --noconfirm $*" ;;
    esac
}

REQUIRED_COMMANDS=(bluetoothctl l2ping loginctl systemctl timeout)
OPTIONAL_COMMANDS=(hcitool)

# packages_for FAMILY COMMAND...: prints the distinct packages providing the commands, or fails.
packages_for() {
    local family=$1 cmd pkg packages=()
    shift
    for cmd in "$@"; do
        pkg=$(package_for "$family" "$cmd")
        [ -n "$pkg" ] || { warn "do not know which $family package provides $cmd"; return 1; }
        [[ " ${packages[*]} " == *" $pkg "* ]] || packages+=("$pkg")
    done
    echo "${packages[*]}"
}

# install_packages FAMILY PACKAGE...: asks, then runs the package manager. Status 1 when declined or failed.
install_packages() {
    local family=$1 line
    shift
    line=$(install_command "$family" "$@")
    if [ "${INSTALL_DEPS:-1}" = 0 ]; then
        info "install them with: sudo $line"
        return 1
    fi
    ask_yes_no "Install $* with: sudo $line ?" y || return 1
    # shellcheck disable=SC2086  # the command line is built above from fixed words and package names
    as_root $line
}

# ensure_dependencies WANT_NAME_REQUESTS(1|0): installs what is missing after asking, or explains and stops.
# Required and optional packages are installed separately: hcitool is not packaged everywhere (RHEL 9+).
ensure_dependencies() {
    local want_optional=$1 family cmd pkgs missing=() optional=()
    family=$(distro_family)
    for cmd in "${REQUIRED_COMMANDS[@]}"; do command -v "$cmd" >/dev/null || missing+=("$cmd"); done
    if [ ${#missing[@]} -gt 0 ]; then
        info "missing: ${missing[*]}"
        [ "$family" != unknown ] || die "unknown distribution: install the BlueZ tools that provide ${missing[*]}, then re-run"
        pkgs=$(packages_for "$family" "${missing[@]}") || die "install ${missing[*]} yourself, then re-run"
        # shellcheck disable=SC2086  # package names are single words
        install_packages "$family" $pkgs || die "cannot continue without ${missing[*]}"
        for cmd in "${missing[@]}"; do command -v "$cmd" >/dev/null || die "$cmd is still missing after the install"; done
    fi
    # Looked up after the required install: on Debian the same package brings hcitool.
    if [ "$want_optional" = 1 ]; then
        for cmd in "${OPTIONAL_COMMANDS[@]}"; do command -v "$cmd" >/dev/null || optional+=("$cmd"); done
    fi
    if [ ${#optional[@]} -gt 0 ]; then
        info "optional, missing: hcitool (lets most probes run without opening a link, so the phone is not shown as connected)"
        if [ "$family" = unknown ] || ! pkgs=$(packages_for "$family" "${optional[@]}"); then
            warn "continuing without hcitool: every probe will use l2ping"
        else
            # shellcheck disable=SC2086
            install_packages "$family" $pkgs || warn "continuing without hcitool: every probe will use l2ping"
        fi
    fi
    ok "bluetoothctl, l2ping and loginctl found$(command -v hcitool >/dev/null && echo ', hcitool too')"
}
