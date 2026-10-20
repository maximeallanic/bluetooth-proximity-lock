# Contributing

Thanks for helping. The most useful contribution right now is a **report from a setup we have not tested**:
another desktop, distribution, Bluetooth controller or phone. Say what you ran, what you expected and what the
journal (`journalctl -u bluetooth-proximity-lock@$USER`) and `verify.sh` printed. Remove your phone's name and
Bluetooth address from anything you paste.

## Ways to contribute

- **Report a bug or a compatibility result** in an issue.
- **Improve the documentation or translate it.** The README and docs are English first; a translation is a new
  `README.<lang>.md` linked from the English one.
- **Fix something or add a feature**: open an issue first for anything beyond a small fix, so that nobody spends
  time on a change that will not be merged.

## How to contribute code

1. Fork, then branch from `main` as `type/short-description` (`feat`, `fix`, `docs`, `test`, `ci`, `chore`).
2. Keep the change focused; add or update tests for the behaviour you changed.
3. Run the checks below.
4. Commit with [Conventional Commits](https://www.conventionalcommits.org/) messages in English
   (`fix(probe): treat "Connection refused" as inconclusive`).
5. Open a pull request against `main` describing what changed and how you checked it.

By contributing you agree that your work is released under the repository licence (MIT). You are responsible for
what you submit, including anything produced with the help of a tool: read it, run it, be able to explain it.

## Ground rules

- **English in the code**: identifiers, comments, log lines, messages. Tool output that the code parses is read
  with `LC_ALL=C`; nothing may assume the desktop's language. Device names are free text in any script: never
  decide anything from a name (the phone is recognised by its Bluetooth class).
- **Never unlock.** This tool only locks. A change that unlocks, or weakens the "once per absence" rule, will not
  be merged.
- **An unclear probe is not an absence.** Only a page timeout or an unanswered echo proves the phone is gone;
  anything else stays inconclusive. False locks are the bug this design exists to prevent.
- **Fix causes, not symptoms**: no retry loop that hides a failure, no `|| true` that swallows an error, no
  special case that makes one test pass.
- **No file over 500 lines**, and no real Bluetooth address in the repository (tests use `00:11:22:33:44:xx`).
- **Root stays sandboxed.** New commands the daemon runs must work under the unit's restrictions; say in the PR
  which capability or address family they need.

## Layout

| Path | What |
|---|---|
| `bin/bluetooth-proximity-lock` | The daemon (also `--probe`, `--check-config`). |
| `systemd/bluetooth-proximity-lock@.service` | The hardened template unit. |
| `install.sh`, `uninstall.sh`, `verify.sh` | Entry points. `install.sh` also bootstraps the one-line install. |
| `lib/` | `common` (messages, paths, questions), `deps` (distributions and packages), `phone` (the picker). |
| `scripts/release.sh` | Release checks, tarball build and SHA-256 pin. |
| `tests/` | Tests, below. |

## Tests

```sh
tests/run.sh                    # every test; no Bluetooth, no root, no running systemd needed
shellcheck -x install.sh uninstall.sh verify.sh bin/bluetooth-proximity-lock lib/*.sh tests/*.sh scripts/*.sh
```

The daemon tests run the real `bin/bluetooth-proximity-lock` against fake `hcitool`, `l2ping`, `loginctl`, clock
and `sleep` commands (`tests/lib.sh`) with a sandboxed `PATH`, so nothing from your machine can leak in and no
radio is used. The installer tests run `install.sh`, `verify.sh` and `uninstall.sh` against a staged root
(`BPL_ROOT`) with fake `bluetoothctl`, `systemctl` and package managers. The bootstrap test pipes `install.sh` to
`bash` the way `curl | bash` does, with a `file://` release.

What the tests cannot cover: a real Bluetooth controller and phone, and a real screen locker. A change to the
probe needs a manual check in dry run (`./install.sh --dry-run`, then walk away with the phone and read the
journal); say in the PR what you saw.

## Releases (maintainers)

```sh
scripts/release.sh check 0.1.0     # versions, CHANGELOG, clean tree
git tag -a v0.1.0 -m v0.1.0
scripts/release.sh build 0.1.0     # dist/ tarball from the tag + SHA-256; prints the gh command
# push the tag, create the GitHub release with the printed command, then:
scripts/release.sh pin 0.1.0       # checks the published file, pins it in install.sh
```

The one-line install only starts working once the pin commit is on `main`.
