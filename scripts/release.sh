#!/usr/bin/env bash
# Release helper. It never pushes, tags or publishes anything: it checks, builds, verifies and prints the
# commands to run yourself.
#
#   scripts/release.sh check VERSION   the tree is ready to tag VERSION (format, versions, CHANGELOG, clean tree)
#   scripts/release.sh build VERSION   after `git tag vVERSION`: dist/bluetooth-proximity-lock-VERSION.tar.gz
#                                      from the tag, its SHA-256, and the `gh release create` command
#   scripts/release.sh pin VERSION     after the upload: downloads the published tarball, checks it is
#                                      byte-identical to dist/, then pins it in install.sh (the one-line
#                                      install starts working only from that commit on main)
#   scripts/release.sh lint            install.sh's pin is empty or well formed (CI)
#
# VERSION looks like 0.1.0 or 0.2.0-rc1, without the leading v.
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
NAME=bluetooth-proximity-lock
REPO=maximeallanic/$NAME
die() { echo "error: $*" >&2; exit 1; }
usage() { sed -n '2,/^# VERSION/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }

pinned() { sed -n "s/^$1=\"\\(.*\\)\"\$/\\1/p" "$ROOT/install.sh"; }

lint() {
    local version sha
    version=$(pinned RELEASE_VERSION)
    sha=$(pinned RELEASE_SHA256)
    [ "$(grep -c '^RELEASE_VERSION=' "$ROOT/install.sh")" = 1 ] || die "install.sh must have one RELEASE_VERSION line"
    [ "$(grep -c '^RELEASE_SHA256=' "$ROOT/install.sh")" = 1 ] || die "install.sh must have one RELEASE_SHA256 line"
    if [ -z "$version" ] && [ -z "$sha" ]; then echo "install.sh: no release pinned yet"; return 0; fi
    [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$ ]] || die "install.sh: bad RELEASE_VERSION '$version'"
    [[ $sha =~ ^[0-9a-f]{64}$ ]] || die "install.sh: RELEASE_SHA256 is not 64 lowercase hex digits"
    echo "install.sh pins $version ($sha)"
}

check() {
    local version=$1 found
    found=$("$ROOT/bin/$NAME" --version | cut -d' ' -f2)
    [ "$found" = "$version" ] || die "bin/$NAME says $found, expected $version (edit VERSION= there)"
    grep -q "^## \[$version\]" "$ROOT/CHANGELOG.md" || die "CHANGELOG.md has no '## [$version]' section"
    [ -z "$(git -C "$ROOT" status --porcelain)" ] || die "the working tree is not clean"
    lint >/dev/null
}

tarball() { echo "$ROOT/dist/$NAME-$1.tar.gz"; }

build() {
    local version=$1 out sha
    check "$version"
    git -C "$ROOT" rev-parse -q --verify "refs/tags/v$version" >/dev/null ||
        die "tag v$version does not exist yet: git tag -a v$version -m v$version"
    out=$(tarball "$version")
    mkdir -p "$ROOT/dist"
    # gzip -n: no file name or time stamp in the header, so the same tag always gives the same bytes.
    git -C "$ROOT" archive --format=tar --prefix="$NAME-$version/" "v$version" | gzip -n -9 > "$out"
    sha=$(sha256sum "$out" | cut -d' ' -f1)
    echo "$sha  $(basename "$out")" > "$out.sha256"
    echo "Built $out"
    echo "SHA-256 $sha"
    echo
    echo "Next, yourself:"
    echo "  git push origin v$version"
    echo "  gh release create v$version '$out' '$out.sha256' --repo $REPO --verify-tag --title v$version \\"
    echo "      --notes-file <(sed -n '/^## \\[$version\\]/,/^## \\[/p' CHANGELOG.md | sed '1d;\$d')"
    echo "  scripts/release.sh pin $version"
}

pin() {
    local version=$1 out local_sha remote_sha tmp
    out=$(tarball "$version")
    [ -f "$out" ] || die "$out not found: run scripts/release.sh build $version first"
    local_sha=$(sha256sum "$out" | cut -d' ' -f1)
    tmp=$(mktemp)
    curl -fsSL -o "$tmp" "https://github.com/$REPO/releases/download/v$version/$NAME-$version.tar.gz" ||
        { rm -f -- "$tmp"; die "the release asset is not downloadable yet"; }
    remote_sha=$(sha256sum "$tmp" | cut -d' ' -f1)
    rm -f -- "$tmp"
    [ "$remote_sha" = "$local_sha" ] || die "the published tarball ($remote_sha) differs from dist/ ($local_sha)"
    sed -i "s/^RELEASE_VERSION=\".*\"\$/RELEASE_VERSION=\"$version\"/; s/^RELEASE_SHA256=\".*\"\$/RELEASE_SHA256=\"$local_sha\"/" \
        "$ROOT/install.sh"
    lint
    echo "Next, yourself: git commit -am 'chore(release): pin v$version in install.sh' && git push"
}

[ $# -ge 1 ] || { usage; exit 1; }
case "$1" in
    -h | --help) usage; exit 0 ;;
    lint) lint; exit 0 ;;
esac
[ $# -eq 2 ] || die "usage: scripts/release.sh check|build|pin VERSION"
[[ $2 =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$ ]] || die "bad version '$2' (like 0.1.0 or 0.2.0-rc1)"
case "$1" in
    check) check "$2"; echo "ready to tag v$2: git tag -a v$2 -m v$2" ;;
    build) build "$2" ;;
    pin) pin "$2" ;;
    *) die "unknown command: $1" ;;
esac
