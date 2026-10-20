#!/usr/bin/env bash
# Fakes for the installer tests: a staged root (BPL_ROOT), bluetoothctl, systemctl and package managers.
# Source after lib.sh. Every fake appends its call to $SANDBOX/calls.
# shellcheck disable=SC2034  # PHONE2, BUDS and POWERED are used by the test files and the fakes

TEST_USER=nobody   # exists on every distribution, and is not root
PHONE1=00:11:22:33:44:01
PHONE2=00:11:22:33:44:02
BUDS=00:11:22:33:44:03

# new_install_sandbox [family]: staged root with os-release for debian (default), fedora, rhel or arch.
new_install_sandbox() {
    new_sandbox
    local family=${1:-debian}
    STAGE="$SANDBOX/root"
    mkdir -p "$STAGE/etc" "$STAGE/run/systemd/system"
    case "$family" in
        debian) printf 'ID=debian\n' > "$STAGE/etc/os-release" ;;
        fedora) printf 'ID=fedora\n' > "$STAGE/etc/os-release" ;;
        rhel) printf 'ID="rocky"\nID_LIKE="rhel centos fedora"\n' > "$STAGE/etc/os-release" ;;
        arch) printf 'ID=arch\n' > "$STAGE/etc/os-release" ;;
    esac
    # The installer and its helpers need these real tools on top of the daemon's.
    local tool
    for tool in awk cmp cut dirname head id install mkdir mktemp mv rm rmdir stat tr uname; do
        ln -s "$(command -v "$tool")" "$SANDBOX/sys/$tool"
    done
    fake_systemctl
    fake_logind graphical no
    fake_bluetooth present
    paired=("$PHONE1 phone 0x5a020c Test Phone" "$BUDS audio 0x240404 Test Phone Buds")
    POWERED=yes
}

# fake_bluetoothctl: devices come from the "paired" array, "MAC kind class name"; MACs not in it are unknown.
fake_bluetoothctl() {
    local entry mac class name
    : > "$SANDBOX/devices"
    for entry in "${paired[@]}"; do
        read -r mac _ class name <<< "$entry"
        printf '%s\t%s\t%s\n' "$mac" "$class" "$name" >> "$SANDBOX/devices"
    done
    cat > "$SANDBOX/bin/bluetoothctl" <<EOF
#!/usr/bin/env bash
echo "bluetoothctl \$*" >> "$SANDBOX/calls"
case "\$1" in
    show) printf 'Controller 00:AA:BB:CC:DD:EE (public)\n\tPowered: $POWERED\n' ;;
    devices) while IFS=\$'\t' read -r mac class name; do echo "Device \$mac \$name"; done < "$SANDBOX/devices" ;;
    info)
        line=\$(grep "^\$2"\$'\t' "$SANDBOX/devices") || { echo "Device \$2 not available"; exit 1; }
        IFS=\$'\t' read -r mac class name <<< "\$line"
        printf 'Device %s (public)\n\tName: %s\n\tAlias: %s\n\tClass: %s (1)\n\tPaired: yes\n\tTrusted: yes\n' \
            "\$mac" "\$name" "\$name" "\$class"
        ;;
    *) exit 1 ;;
esac
EOF
    chmod +x "$SANDBOX/bin/bluetoothctl"
}

fake_systemctl() {
    cat > "$SANDBOX/bin/systemctl" <<EOF
#!/usr/bin/env bash
echo "systemctl \$*" >> "$SANDBOX/calls"
case "\$*" in
    *"show -P NeedDaemonReload"*) echo no ;;
    *"ActiveEnterTimestamp"*) echo @9999999999 ;;
    "is-enabled --quiet "*) exit 0 ;;
    "is-enabled "*) [ -e "$SANDBOX/root/etc/systemd/system/bluetooth-proximity-lock@.service" ] && echo enabled || echo not-found ;;
esac
exit 0
EOF
    cat > "$SANDBOX/bin/journalctl" <<'EOF'
#!/usr/bin/env bash
echo "bluetooth-proximity-lock 0.1.0 for nobody: started"
EOF
    chmod +x "$SANDBOX/bin/systemctl" "$SANDBOX/bin/journalctl"
}

# hide_tool TOOL...: the tool disappears from PATH; a fake package manager brings it back.
hide_tool() {
    local tool
    for tool in "$@"; do mv "$SANDBOX/bin/$tool" "$SANDBOX/hidden-$tool"; done
}

# fake_package_manager NAME [fail]: "installs" every hidden tool, or fails like a missing package.
fake_package_manager() {
    local fail=${2:-}
    cat > "$SANDBOX/bin/$1" <<EOF
#!/usr/bin/env bash
echo "$1 \$*" >> "$SANDBOX/calls"
[ -z "$fail" ] || exit 100
for hidden in "$SANDBOX"/hidden-*; do
    [ -e "\$hidden" ] && mv "\$hidden" "$SANDBOX/bin/\${hidden##*/hidden-}"
done
exit 0
EOF
    chmod +x "$SANDBOX/bin/$1"
}

# installer ARGS...: runs install.sh against the staged root, output in $SANDBOX/out; prints the status.
installer() {
    fake_bluetoothctl
    BPL_ROOT="$STAGE" PATH="$SANDBOX_PATH" NO_COLOR=1 bash "$REPO_DIR/install.sh" --user "$TEST_USER" "$@" \
        > "$SANDBOX/out" 2>&1 < /dev/null
    echo $?
}

staged_conf() { echo "$STAGE/etc/bluetooth-proximity-lock/$TEST_USER.conf"; }
conf_value() { sed -n "s/^$1=//p" "$(staged_conf)"; }
