#!/usr/bin/env bash
# The one-line install: install.sh read from a pipe downloads the pinned release, checks its SHA-256 and
# runs the installer inside it. The "download" is a file:// URL to a tarball built from this tree.
set -uo pipefail
# shellcheck source=tests/lib.sh
source "$(dirname "$0")/lib.sh"
# shellcheck source=tests/fakes_install.sh
source "$(dirname "$0")/fakes_install.sh"

VERSION=9.9.9
new_install_sandbox
for tool in curl tar gzip sha256sum; do ln -s "$(command -v "$tool")" "$SANDBOX/sys/$tool"; done
mkdir -p "$SANDBOX/releases/v$VERSION"
tarball="$SANDBOX/releases/v$VERSION/bluetooth-proximity-lock-$VERSION.tar.gz"
tar -C "$REPO_DIR" --transform "s,^,bluetooth-proximity-lock-$VERSION/," -czf "$tarball" \
    bin lib systemd install.sh uninstall.sh verify.sh
sha=$(sha256sum "$tarball" | cut -d' ' -f1)

# pinned_installer VERSION SHA: install.sh with the given pin, as `curl | bash` would receive it.
pinned_installer() {
    sed "s/^RELEASE_VERSION=\".*\"/RELEASE_VERSION=\"$1\"/; s/^RELEASE_SHA256=\".*\"/RELEASE_SHA256=\"$2\"/" \
        "$REPO_DIR/install.sh"
}

# piped SCRIPT_FILE ARGS...: runs `bash -s -- ARGS < SCRIPT_FILE` (what `curl ... | bash -s -- ARGS` does).
piped() {
    local script=$1
    shift
    fake_bluetoothctl
    mkdir -p "$SANDBOX/tmp"
    TMPDIR="$SANDBOX/tmp" BPL_ROOT="$STAGE" BPL_RELEASE_BASE_URL="file://$SANDBOX/releases" PATH="$SANDBOX_PATH" NO_COLOR=1 \
        bash -s -- "$@" < "$script" > "$SANDBOX/out" 2>&1
    echo $?
}

t=no_release_yet_is_refused_clearly
pinned_installer "" "" > "$SANDBOX/as-published.sh"   # a checkout whose release is not pinned yet
check $t "status" "$(piped "$SANDBOX/as-published.sh" --yes)" 1
check_contains $t "$SANDBOX/out" "no release of bluetooth-proximity-lock has been published yet"
check_contains $t "$SANDBOX/out" "git clone https://github.com/maximeallanic/bluetooth-proximity-lock.git"

t=pinned_release_installs
pinned_installer "$VERSION" "$sha" > "$SANDBOX/pinned.sh"
check $t "status" "$(piped "$SANDBOX/pinned.sh" --user "$TEST_USER" --yes)" 0
check_contains $t "$SANDBOX/out" "Downloading bluetooth-proximity-lock $VERSION"
check $t "PHONE_MAC" "$(conf_value PHONE_MAC)" "$PHONE1"
check $t "temporary files left" "$(find "$SANDBOX/tmp" -mindepth 1 | wc -l)" 0

t=options_reach_the_installer
check $t "status" "$(piped "$SANDBOX/pinned.sh" --user "$TEST_USER" --yes --lock)" 0
check $t "DRY_RUN" "$(conf_value DRY_RUN)" no

t=tampered_release_is_refused
rm -rf -- "${STAGE:?}/usr" "${STAGE:?}/etc/systemd" "${STAGE:?}/etc/bluetooth-proximity-lock"
pinned_installer "$VERSION" "$(printf '0%.0s' {1..64})" > "$SANDBOX/wrong.sh"
check $t "status" "$(piped "$SANDBOX/wrong.sh" --user "$TEST_USER" --yes)" 1
check_contains $t "$SANDBOX/out" "does not match its pinned SHA-256: refusing to run it"
check $t "nothing installed" "$([ -e "$STAGE/usr/local/bin/bluetooth-proximity-lock" ] && echo yes || echo no)" no

t=missing_release_is_reported
pinned_installer 9.9.8 "$sha" > "$SANDBOX/missing.sh"
check $t "status" "$(piped "$SANDBOX/missing.sh" --user "$TEST_USER" --yes)" 1
check_contains $t "$SANDBOX/out" "could not download"
drop_sandbox

t=release_pin_lint
check $t "status" "$(bash "$REPO_DIR/scripts/release.sh" lint >/dev/null 2>&1; echo $?)" 0

summary
