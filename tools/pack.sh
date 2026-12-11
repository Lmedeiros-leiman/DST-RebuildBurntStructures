#!/usr/bin/env bash
# Builds the upload folder and records uploads in releases.txt.
#   tools/pack.sh                    build build/rebuild-burnt-structures/ from a clean tree
#   tools/pack.sh --record CHANNEL   after uploading that build to the CHANNEL (test|live)
#                                    Workshop item: add its line to releases.txt; live also
#                                    tags the commit v<version>
# Workshop item ids live in workshop.ids. Bump version in modinfo.lua before every upload.
set -euo pipefail
cd "$(dirname "$0")/.."
NAME=rebuild-burnt-structures
OUT=build/$NAME
die() { echo "pack.sh: $*" >&2; exit 1; }

version=$(sed -n 's/^version = "\(.*\)"$/\1/p' modinfo.lua)
[[ -n $version ]] || die "no version in modinfo.lua"

if [[ ${1:-} == --record ]]; then
    channel=${2:-}
    [[ $channel == test || $channel == live ]] || die "usage: pack.sh --record test|live"
    [[ -f $OUT.pack ]] || die "no build to record (run tools/pack.sh first)"
    # shellcheck disable=SC1091
    . "$OUT.pack"   # pack_version, pack_commit
    [[ $pack_version == "$version" ]] || die "build is $pack_version, modinfo.lua says $version: rebuild"
    id=$(sed -n "s/^$channel=\([0-9]*\)$/\1/p" workshop.ids)
    [[ -n $id ]] || die "no $channel item id in workshop.ids"
    if grep -qE "^[^#].*\| $channel +\| $version +\|" releases.txt; then
        die "$version is already recorded on $channel"
    fi
    if [[ $channel == live ]]; then
        # Tag before writing the ledger line, so a failed tag leaves no record behind.
        git rev-parse -q --verify "refs/tags/v$version" > /dev/null && die "tag v$version already exists"
        git tag "v$version" "$pack_commit"
        echo "tagged v$version; push it: git push origin v$version"
    fi
    printf '%s | %-7s | %-7s | %s | %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$channel" "$version" "$pack_commit" "$id" >> releases.txt
    echo "recorded $version on $channel ($id); commit releases.txt"
    exit 0
fi

[[ -z ${1:-} ]] || die "usage: pack.sh [--record test|live]"
[[ -z $(git status --porcelain) ]] || die "uncommitted changes: commit first, so the build matches a commit"
lua5.1 test/test_plan.lua > /dev/null || die "tests fail (lua5.1 test/test_plan.lua)"

rm -rf "$OUT"
mkdir -p "$OUT"
cp -r modinfo.lua modmain.lua scripts LICENSE "$OUT/"
for f in modicon.tex modicon.xml; do [[ -f $f ]] && cp "$f" "$OUT/"; done
printf 'pack_version=%s\npack_commit=%s\n' "$version" "$(git rev-parse --short HEAD)" > "$OUT.pack"
echo "built $OUT ($version, $(git rev-parse --short HEAD))"
echo "upload that folder to the test or live item in workshop.ids, then: tools/pack.sh --record test|live"
