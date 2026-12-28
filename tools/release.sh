#!/bin/sh
# Publishes the version written in _meta.lua: the code on GitHub, the tag vX.Y.Z and a release with
# lumina.koplugin.zip, which is what "Check for updates" downloads (lumina/data/updater.lua).
#
#   tools/release.sh notes.md        notes.md: what is new, shown on the device before updating
#   tools/release.sh --pack out.zip  only makes the package
#   tools/release.sh --beta          sends this commit to the beta branch, which is what "Check for updates"
#                                    downloads in the Beta channel. Neither main nor the releases change
#
# Needs git and gh (GitHub's command line, signed in).
set -eu
notes=
case "${1:-}" in
    "" | --pack | --beta) ;;
    /*) notes=$1 ;;
    *) notes=$PWD/$1 ;;
esac
cd "$(dirname "$0")/.."

fail() { echo "$1" >&2; exit 1; }
fact() { sed -n "s/^ *$1 *= *\"\([^\"]*\)\".*/\1/p" _meta.lua; }
pack() { git archive --format=zip --prefix=lumina.koplugin/ -o "$1" HEAD; }
send() { git -c credential.helper= -c credential.helper='!gh auth git-credential' push "https://github.com/$repo.git" "$1"; }
tests() { for t in tests/*.lua; do luajit "$t" >/dev/null || fail "A test failed: $t"; done; }

version=$(fact VERSION)
repo=$(fact REPO)
tag="v$version"

[ $# -ge 1 ] || fail "Use: tools/release.sh notes.md"
# (the notes may be in this folder without being part of the plugin)
[ -z "$(git status --porcelain | grep -vxF "?? ${notes#"$PWD"/}")" ] || fail "There are changes not committed yet."
# KOReader leaves a folder like this beside each file it opens, with the path of this computer inside.
sdr=$(git ls-files | grep -E '\.sdr/' || true)
[ -z "$sdr" ] || fail "Files of KOReader in the repository. Take them out with git rm -r: $sdr"
# A device tells one beta from another, and a beta from its release, by the commit written in the package.
git archive HEAD _meta.lua | tar -xO | grep -qF "\"$(git rev-parse HEAD)\"" || fail "The package does not say its commit (COMMIT, in _meta.lua)."
if [ "$1" = "--pack" ]; then
    pack "${2:?Use: tools/release.sh --pack out.zip}"
    exit
fi
if [ "$1" = "--beta" ]; then
    tests
    send "HEAD:refs/heads/$(fact BETA)"
    exit
fi

[ -f "$notes" ] || fail "No such file: $1"
[ "$(git branch --show-current)" = main ] || fail "Releases come out of the main branch."
if gh release view "$tag" --repo "$repo" >/dev/null 2>&1; then
    fail "$tag is already out. Change VERSION in _meta.lua."
fi
tests

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
pack "$work/lumina.koplugin.zip"
send main
gh release create "$tag" "$work/lumina.koplugin.zip" --repo "$repo" --target "$(git rev-parse HEAD)" \
    --title "Lumina $version" --notes-file "$notes"
