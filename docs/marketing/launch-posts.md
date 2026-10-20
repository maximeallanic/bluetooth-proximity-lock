# Launch posts

Drafts for the first announcement. **Read the venue rules below first**: several venues now remove posts
written by a language model, and Hacker News forbids generated or AI-edited text outright. Treat these
drafts as a fact sheet and an outline, and post in your own words.

Every claim below is backed by the repository; keep it that way when you rewrite. In particular, keep these
visible wherever you post: tested on GNOME only, the public packaging has not yet run on real hardware, iPhones
are untested, battery cost is not measured.

## Before posting

- Publish v0.1.0 and pin it (`scripts/release.sh check|build|pin 0.1.0`, see the script's header), so the one-line install in the README works. Until
  then, every post must give the `git clone` path.
- Install from the public repository on your own machine at least once, in dry run then with `--lock`, so that
  "not yet run on real hardware from this repository's packaging" can be removed from the README and here.
- Upload `docs/marketing/social-preview.png` as the repository's social preview: it is the image every link
  preview on Reddit, Mastodon and HN-adjacent sites will show.
- Space the posts out (one venue a day) and stay around for the comments on each.

## Venue rules (checked 2026-10-20)

| Venue | Self-promotion | AI-written content |
|---|---|---|
| Hacker News, Show HN | Allowed for something you made that people can try, without signups; you must be around to discuss it. Not for minor releases or landing pages. Do not ask anyone for upvotes or comments. | Guidelines: "Don't post generated text or AI-edited text. HN is for conversation between humans." Write the post and the first comment yourself. |
| r/gnome | Check the sidebar before posting. | GNOME Discourse adopted r/gnome's policy on 2026-07-01: posts written entirely by an LLM, and posts announcing projects written entirely by an LLM, are removed. Write the post yourself; be ready to say how the project was made. |
| r/linux | Could not be read from here (Reddit blocked the request): read the sidebar rules before posting. Reddit's site-wide norm is to take part in the community, not only post your own links. | Unknown; assume the same expectation as r/gnome. |
| r/privacy | Not recommended: it is about privacy, and this is a screen-lock convenience. A post there invites "this is not a security feature" replies, which the README itself already says. | — |
| Mastodon / Fediverse | No central rule; follow your instance's rules. Hashtags are how posts are found: use a few, in CamelCase for screen readers. | Instance rules vary; many people expect disclosure. |

## Show HN

Title (71 characters, limit 80):

> Show HN: Lock your Linux session when your phone leaves Bluetooth range

URL: `https://github.com/maximeallanic/bluetooth-proximity-lock`

First comment, outline (write it yourself; HN forbids generated text):

1. **[Placeholder: your motivation. Why you built it, what you used before, what went wrong. One short
   paragraph, in your own words.]**
2. What it does: a small Bash daemon, one hardened systemd unit per user. Locks the session through
   `loginctl lock-session` when the paired phone has been gone for 3 probes in a row and 120 seconds. Never
   unlocks.
3. The interesting part: no RSSI. Link RSSI needs an open connection and LE RSSI stayed frozen on your setup.
   It asks for the phone's name (no connection), and when that fails, `l2ping` decides. An empty name was
   not proof of absence: an Intel AX211 answered 0 name requests out of 43 while a Quick Share client kept
   BlueZ discovering, which locked the session six times in twenty minutes. So a probe has three answers, and
   only a page timeout counts as "gone".
4. Calibration: 267 probes in 31 minutes over four phone positions, no false absence.
5. Limits, upfront: tested on GNOME 51 only; KDE, Cinnamon and Xfce verified from their source; iPhones
   untested; the public packaging is new; anyone who can spoof your phone's Bluetooth address nearby can keep
   it from locking, so it is a convenience on top of the idle lock, not a replacement.
6. What you would like: reports from other hardware, a battery measurement, someone to test the non-root unit.

## r/linux

Title:

> I made a daemon that locks my Linux session when my phone leaves Bluetooth range (lock-only, never unlocks)

Body outline (rewrite in your own words):

- **[Placeholder: one or two sentences on why you wanted it: Windows Dynamic Lock, ChromeOS Smart Lock,
  BlueProximity, forgetting to lock at work...]**
- How it decides, in three lines: name request every 5 s (no connection, the phone does not show as
  connected); no name, then `l2ping`; echo = present, page timeout = absent, anything else ignored. Lock after
  3 absences and 120 s, once.
- Why not RSSI, in one line, with the link to `docs/how-it-works.md`.
- Install: `git clone … && ./install.sh`; first install is a dry run that only writes "would lock" in the
  journal.
- Compatibility in one honest line: GNOME tested; KDE Plasma, Cinnamon, Xfce verified from source; Sway and
  Hyprland need an idle daemon that reacts to `Lock`; iPhone untested.
- Ask: "If you try it on KDE or with an iPhone, I would love to hear how it went."

## r/gnome

Title:

> Lock GNOME when your phone walks away: a small Bluetooth daemon, no extension needed

Body outline:

- **[Placeholder: your motivation, and how the project was made, since r/gnome removes LLM-written projects.]**
- Tested on GNOME 51 (Wayland) daily. Works through logind's `Lock` signal, so there is no Shell extension to
  break at the next GNOME release; GNOME's `LockedHint` lets it stop probing while the screen is locked.
- It never unlocks: GNOME's lock screen and your password stay in charge.
- Same three-line "how it decides" and dry-run install as above.

## Mastodon

Draft (486 characters as typed, 452 as Mastodon counts it since a link counts as 23; limit 500). Rewrite if you prefer, keep the facts:

> I built a small daemon that locks my Linux session when my phone leaves Bluetooth range, like Windows
> Dynamic Lock. It never unlocks anything.
>
> Nothing to install on the phone, no permanent connection: a name request, then l2ping to prove the phone
> is really gone, so a busy radio does not lock me at my desk. Dry run by default.
>
> Tested on GNOME. KDE, Cinnamon, Xfce and iPhone reports welcome.
>
> https://github.com/maximeallanic/bluetooth-proximity-lock
>
> #Linux #GNOME #Bluetooth #FOSS

Attach `docs/marketing/how-it-decides.svg` exported as PNG
(`rsvg-convert -w 2000 how-it-decides.svg -o how-it-decides.png`) with this alt text:

> Flow chart. Every 5 seconds a name request goes to the phone. A name back means present. No name: l2ping
> decides. An echo means present, a page timeout means absent, anything else is inconclusive and ignored.
> After 3 absences in a row and 120 seconds, the session is locked once. It never unlocks.
