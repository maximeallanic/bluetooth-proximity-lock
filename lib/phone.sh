#!/usr/bin/env bash
# Phone selection among the paired Bluetooth devices. Everything here only reads BlueZ state.
#
# A phone is recognised by its Bluetooth Class of Device (major device class 2, "Phone"), never by its
# name: names are free text in any language, and earbuds are often named after the phone they came with.
# BlueZ also derives "Icon: phone" from the same class; it is used when the class is not reported.

# Prints "MAC<TAB>kind<TAB>name" for every paired device; kind is "phone" or "other".
paired_devices() {
    local mac info name class icon kind
    for mac in $(timeout 10 bluetoothctl devices 2>/dev/null | awk '$1 == "Device" { print $2 }'); do
        valid_mac "$mac" || continue
        info=$(timeout 10 bluetoothctl info "$mac" 2>/dev/null) || continue
        grep -q $'^\tPaired: yes' <<< "$info" || continue
        name=$(sed -n $'s/^\tAlias: //p' <<< "$info" | head -n 1)
        [ -n "$name" ] || name=$(sed -n $'s/^\tName: //p' <<< "$info" | head -n 1)
        class=$(sed -n $'s/^\tClass: \\(0x[0-9A-Fa-f]*\\).*/\\1/p' <<< "$info" | head -n 1)
        icon=$(sed -n $'s/^\tIcon: //p' <<< "$info" | head -n 1)
        kind=other
        if [ -n "$class" ]; then
            [ $(((class >> 8) & 0x1f)) -eq 2 ] && kind=phone
        elif [ "$icon" = phone ]; then
            kind=phone
        fi
        printf '%s\t%s\t%s\n' "$mac" "$kind" "${name:-(no name)}"
    done
}

# Adapter present and powered? BlueZ owns that state; the installer never changes it.
bluetooth_ready() {
    local show
    show=$(timeout 10 bluetoothctl show 2>/dev/null) || return 1
    grep -q $'^\tPowered: yes' <<< "$show"
}

# shellcheck disable=SC2034  # PHONE_MAC and PHONE_NAME are the result, read by install.sh
# pick_phone [MAC]: sets PHONE_MAC and PHONE_NAME. With a MAC, checks it is paired (any device class).
pick_phone() {
    local wanted=${1:-} devices line phones=() others=() i choice
    devices=$(paired_devices)
    if [ -n "$wanted" ]; then
        valid_mac "$wanted" || die "--phone expects a Bluetooth address like 00:11:22:33:44:55, got: $wanted"
        line=$(awk -F '\t' -v mac="${wanted^^}" '$1 == mac { print; exit }' <<< "$devices")
        [ -n "$line" ] || die "$wanted is not a paired device. Pair the phone first (system Bluetooth settings, or bluetoothctl)."
        PHONE_MAC=${line%%$'\t'*}
        PHONE_NAME=${line##*$'\t'}
        [ "$(cut -f 2 <<< "$line")" = phone ] || warn "$PHONE_NAME does not report itself as a phone; using it as asked"
        return 0
    fi
    while IFS= read -r line; do
        [ -n "$line" ] || continue
        if [ "$(cut -f 2 <<< "$line")" = phone ]; then phones+=("$line"); else others+=("$line"); fi
    done <<< "$devices"
    if [ ${#phones[@]} -eq 0 ]; then
        bad "no paired phone found"
        if [ ${#others[@]} -gt 0 ]; then
            info "Paired devices that are not phones:"
            for line in "${others[@]}"; do info "  $(cut -f 3 <<< "$line")  ($(cut -f 1 <<< "$line"))"; done
            info "To use one anyway (a tablet, a watch): re-run with --phone XX:XX:XX:XX:XX:XX"
        fi
        die "pair your phone with this computer first (system Bluetooth settings, or bluetoothctl), then re-run"
    fi
    if [ ${#phones[@]} -eq 1 ]; then
        line=${phones[0]}
        ask_yes_no "Use $(cut -f 3 <<< "$line") ($(cut -f 1 <<< "$line"))?" y || die "nothing chosen: re-run with --phone XX:XX:XX:XX:XX:XX"
    else
        [ "$ASSUME_YES" = 0 ] || die "several paired phones: choose one with --phone XX:XX:XX:XX:XX:XX"
        info "Paired phones:"
        for i in "${!phones[@]}"; do
            info "  $((i + 1))) $(cut -f 3 <<< "${phones[$i]}")  ($(cut -f 1 <<< "${phones[$i]}"))"
        done
        choice=$(ask_choice "Which one do you carry?" "${#phones[@]}")
        line=${phones[$((choice - 1))]}
    fi
    PHONE_MAC=$(cut -f 1 <<< "$line")
    PHONE_NAME=$(cut -f 3 <<< "$line")
}
