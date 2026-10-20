#!/usr/bin/env bash
# Installer, verify and uninstall tests against a staged root (BPL_ROOT) and fake Bluetooth, systemd and
# package managers. Nothing outside the sandbox is touched and no root is needed.
set -uo pipefail
# shellcheck source=tests/lib.sh
source "$(dirname "$0")/lib.sh"
# shellcheck source=tests/fakes_install.sh
source "$(dirname "$0")/fakes_install.sh"

# The phone is picked by its class, not its name: the earbuds are named after it.
t=fresh_install_picks_the_phone_by_class
new_install_sandbox
check $t "status" "$(installer --yes)" 0
check $t "PHONE_MAC" "$(conf_value PHONE_MAC)" "$PHONE1"
check $t "first install is a dry run" "$(conf_value DRY_RUN)" yes
check $t "default delay" "$(conf_value ABSENCE_DELAY)" 120
check $t "program installed" "$([ -x "$STAGE/usr/local/bin/bluetooth-proximity-lock" ] && echo yes)" yes
check $t "unit installed" "$(cmp -s "$REPO_DIR/systemd/bluetooth-proximity-lock@.service" \
    "$STAGE/etc/systemd/system/bluetooth-proximity-lock@.service" && echo same)" same
check $t "helpers installed" "$(cd "$STAGE/usr/local/share/bluetooth-proximity-lock" && find . -type f | sort | tr '\n' ' ')" \
    "./lib/common.sh ./lib/deps.sh ./lib/phone.sh ./uninstall.sh ./verify.sh "
check $t "enable" "$(count "^systemctl enable --quiet bluetooth-proximity-lock@$TEST_USER.service$")" 1
check $t "restart" "$(count "^systemctl restart bluetooth-proximity-lock@$TEST_USER.service$")" 1
check $t "phone probed before install" "$(count "^hcitool name $PHONE1")" 1
check $t "no package manager" "$(count '^apt-get')" 0
check_contains $t "$SANDBOX/out" "journalctl -fu bluetooth-proximity-lock@$TEST_USER.service"

# verify.sh on what was just installed.
t=verify_passes_after_install
BPL_ROOT="$STAGE" PATH="$SANDBOX_PATH" NO_COLOR=1 XDG_CURRENT_DESKTOP=GNOME \
    bash "$STAGE/usr/local/share/bluetooth-proximity-lock/verify.sh" --user "$TEST_USER" > "$SANDBOX/verify" 2>&1
check $t "status" "$?" 0
check_contains $t "$SANDBOX/verify" "the phone answers right now"
check_contains $t "$SANDBOX/verify" "dry run"

# Re-running keeps the phone and the tuned values; --lock switches to real locking.
t=rerun_keeps_settings_and_switches_mode
sed -i 's/^ABSENCE_DELAY=.*/ABSENCE_DELAY=300/' "$(staged_conf)"
paired+=("$PHONE2 phone 0x5a020c Second Phone")
check $t "status" "$(installer --yes --lock --misses 4)" 0
check $t "phone kept although two phones are paired" "$(conf_value PHONE_MAC)" "$PHONE1"
check $t "tuned delay kept" "$(conf_value ABSENCE_DELAY)" 300
check $t "new misses" "$(conf_value MISSED_PROBES)" 4
check $t "DRY_RUN" "$(conf_value DRY_RUN)" no
check $t "config valid for the daemon" "$(bash "$REPO_DIR/bin/bluetooth-proximity-lock" --check-config \
    --user "$TEST_USER" --config "$(staged_conf)" >/dev/null && echo valid)" valid

# A second user keeps the program installed when the first one uninstalls.
t=uninstall_one_user_keeps_the_program
cp "$(staged_conf)" "$STAGE/etc/bluetooth-proximity-lock/someone.conf"
BPL_ROOT="$STAGE" PATH="$SANDBOX_PATH" NO_COLOR=1 bash "$REPO_DIR/uninstall.sh" --user "$TEST_USER" --yes \
    > "$SANDBOX/out" 2>&1
check $t "status" "$?" 0
check $t "disable --now" "$(count "^systemctl disable --now --quiet bluetooth-proximity-lock@$TEST_USER.service$")" 1
check $t "config removed" "$([ -e "$(staged_conf)" ] && echo present || echo gone)" gone
check $t "program kept" "$([ -e "$STAGE/usr/local/bin/bluetooth-proximity-lock" ] && echo kept)" kept

t=uninstall_all_removes_everything
BPL_ROOT="$STAGE" PATH="$SANDBOX_PATH" NO_COLOR=1 bash "$STAGE/usr/local/share/bluetooth-proximity-lock/uninstall.sh" \
    --all --yes > "$SANDBOX/out" 2>&1
check $t "status" "$?" 0
check $t "files left in the staged root" "$(cd "$STAGE" && find etc usr -type f ! -name os-release | wc -l)" 0
check $t "directories left" "$(cd "$STAGE" && find usr etc -mindepth 1 -type d -name '*proximity*' | wc -l)" 0
check $t "disable someone" "$(count '^systemctl disable --now --quiet bluetooth-proximity-lock@someone.service$')" 1
BPL_ROOT="$STAGE" PATH="$SANDBOX_PATH" NO_COLOR=1 bash "$REPO_DIR/uninstall.sh" --yes > "$SANDBOX/out" 2>&1
check $t "second uninstall status" "$?" 0
check_contains $t "$SANDBOX/out" "not installed"
drop_sandbox

t=several_phones_need_a_choice
new_install_sandbox
paired+=("$PHONE2 phone 0x5a020c Second Phone")
check $t "status with --yes and no --phone" "$(installer --yes)" 1
check_contains $t "$SANDBOX/out" "several paired phones: choose one with --phone"
check $t "status with --phone" "$(installer --yes --phone "${PHONE2,,}")" 0
check $t "PHONE_MAC" "$(conf_value PHONE_MAC)" "$PHONE2"
drop_sandbox

t=no_phone_paired
new_install_sandbox
paired=("$BUDS audio 0x240404 Test Phone Buds")
check $t "status" "$(installer --yes)" 1
check_contains $t "$SANDBOX/out" "pair your phone with this computer first"
check_contains $t "$SANDBOX/out" "Test Phone Buds"
check $t "nothing installed" "$([ -e "$STAGE/usr/local/bin/bluetooth-proximity-lock" ] && echo yes || echo no)" no
check $t "non-phone device on request" "$(installer --yes --phone "$BUDS")" 0
check_contains $t "$SANDBOX/out" "does not report itself as a phone"
check $t "unpaired device refused" "$(installer --yes --phone 00:11:22:33:44:99)" 1
check_contains $t "$SANDBOX/out" "is not a paired device"
drop_sandbox

t=absent_phone_stops_the_install
new_install_sandbox
fake_bluetooth absent
check $t "status" "$(installer --yes)" 1
check_contains $t "$SANDBOX/out" "does not answer"
check $t "nothing installed" "$([ -e "$STAGE/usr/local/bin/bluetooth-proximity-lock" ] && echo yes || echo no)" no
check $t "status with --force" "$(installer --yes --force)" 0
drop_sandbox

t=bluetooth_off_stops_the_install
new_install_sandbox
POWERED=no
check $t "status" "$(installer --yes)" 1
check_contains $t "$SANDBOX/out" "Turn Bluetooth on"
check $t "adapter state never changed" "$(count '^bluetoothctl power')" 0
drop_sandbox

t=missing_tools_on_debian
new_install_sandbox debian
hide_tool l2ping hcitool
fake_package_manager apt-get
check $t "status with --no-install-deps" "$(installer --yes --no-install-deps)" 1
check_contains $t "$SANDBOX/out" "sudo apt-get install -y bluez"
check $t "status with --yes" "$(installer --yes)" 0
check $t "apt-get call" "$(count '^apt-get install -y bluez$')" 1
drop_sandbox

t=missing_hcitool_on_fedora_and_arch
for case in "fedora:dnf install -y bluez-deprecated" "arch:pacman -S --needed --noconfirm bluez-deprecated-tools"; do
    new_install_sandbox "${case%%:*}"
    hide_tool hcitool
    fake_package_manager "$(cut -d' ' -f1 <<< "${case#*:}")"
    check $t "status (${case%%:*})" "$(installer --yes)" 0
    check $t "package call (${case%%:*})" "$(count "^${case#*:}$")" 1
    drop_sandbox
done
new_install_sandbox fedora
hide_tool l2ping hcitool
fake_package_manager dnf
check $t "status (fedora, l2ping missing)" "$(installer --yes --no-name-requests)" 0
check $t "l2ping package (fedora)" "$(count '^dnf install -y bluez-libs-devel$')" 1
drop_sandbox

# RHEL 9+ does not build the deprecated tools: a failed optional install is a warning, not a failure.
t=optional_hcitool_failure_is_not_fatal
new_install_sandbox rhel
hide_tool hcitool
fake_package_manager dnf fail
check $t "status" "$(installer --yes)" 0
check_contains $t "$SANDBOX/out" "continuing without hcitool"
drop_sandbox

t=root_is_not_a_protected_user
new_install_sandbox
check $t "status" "$(installer --yes --user root)" 1
check_contains $t "$SANDBOX/out" "cannot be root"
drop_sandbox

summary
