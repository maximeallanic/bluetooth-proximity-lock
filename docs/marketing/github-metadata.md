# GitHub metadata

To paste into the repository settings when it is created. Nothing here is applied automatically.

## Description (About)

> Locks your Linux desktop when your phone walks away over Bluetooth. Lock-only, never unlocks. No app on the
> phone, no permanent connection: a name request, then l2ping to prove an absence, so a busy radio does not
> cause false locks. Any desktop that honours loginctl lock-session. Hardened systemd unit, dry run first.

318 characters (GitHub allows 350).

## Website

Leave empty, or point it to the README's "How it avoids false locks" section once the repository is public.

## Topics (12)

`bluetooth` `linux` `screen-lock` `proximity` `bluez` `systemd` `logind` `gnome` `kde` `privacy` `security`
`dynamic-lock`

Why these: `bluetooth`, `linux`, `screen-lock` and `proximity` are what people search for; `bluez`, `systemd`
and `logind` say how it works; `gnome` (tested) and `kde` (verified from source) are where its users are;
`dynamic-lock` catches people looking for the Windows feature on Linux. `iphone`, `android`, `wayland` were
left out: only an Android phone and GNOME on Wayland have been tested, and a topic reads as a claim.

## Social preview

Upload [social-preview.png](social-preview.png) (1280×640) in *Settings → General → Social preview*. Its
source is [social-preview.svg](social-preview.svg); regenerate the PNG with
`rsvg-convert -w 1280 -h 640 social-preview.svg -o social-preview.png`.

## Name check

**Recommendation: keep `bluetooth-proximity-lock`.** It says what it does in the words people search for
("bluetooth", "proximity", "lock"), and it matches the binary, the systemd unit, the configuration directory
and every path in the docs; renaming would touch all of them.

What a search found on 2026-10-20:

- No AUR package, and no GitHub repository with exactly this name.
- Close names exist, all small: `kinetic-it/bt-proximity-lock-nixos` (Linux, KDE on NixOS),
  `gilbertjuly/Bluetooth-Proximity-Lock` (Android, 2014), `mgrove36/bluetooth-proximity-locker` (2019),
  `monkey-sking/proximity-lock` (Windows), `perrosenlind/proximity-lock` (macOS). None blocks the name, but
  search results will mix them: the description's "Lock-only, never unlocks" is what sets this one apart.
- `BlueProximity` is the old reference; do not use a name that echoes it, to avoid looking like a fork.

Alternatives considered, not recommended:

| Name | For | Against |
|---|---|---|
| `walkaway-lock` | Memorable, says the use case | Loses "bluetooth" in search; sounds like a feature, not a tool |
| `pocketlock` | Short, friendly | Says nothing about Linux or Bluetooth; not checked for clashes |
| `dynlock` | Echoes Windows Dynamic Lock | Opaque to anyone who does not know the Windows feature; leans on a Microsoft feature name |
| `bt-lock` | Short | Too generic to stand out in search; not checked for clashes |
