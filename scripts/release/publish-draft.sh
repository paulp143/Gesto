#!/bin/bash
# Creates the GitHub release for a tag as a draft with the disk image and its checksum (issue #130).
# Usage: publish-draft.sh --tag vX.Y.Z --dir DIR
# DIR must contain Gesto-X.Y.Z.dmg and Gesto-X.Y.Z.dmg.sha256. Environment: GH_TOKEN, GH_REPO.
# The release stays a draft until the maintainer publishes it.
set -euo pipefail

usage() {
    echo "usage: publish-draft.sh --tag vX.Y.Z --dir DIR" >&2
    exit 2
}

tag=""
dir=""
while [ $# -gt 0 ]; do
    case "$1" in
        --tag) [ $# -ge 2 ] || usage; tag=$2; shift 2 ;;
        --dir) [ $# -ge 2 ] || usage; dir=$2; shift 2 ;;
        *) usage ;;
    esac
done
if [ -z "$tag" ] || [ -z "$dir" ]; then usage; fi

tag_re='^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
[[ "$tag" =~ $tag_re ]] || { echo "error: tag '$tag' is not vX.Y.Z" >&2; exit 2; }
version=${tag#v}

dmg="$dir/Gesto-$version.dmg"
sum="$dmg.sha256"
for file in "$dmg" "$sum"; do
    [ -f "$file" ] || { echo "error: $file not found" >&2; exit 1; }
done
(cd "$dir" && shasum -a 256 -c "Gesto-$version.dmg.sha256" >/dev/null) || {
    echo "error: the checksum does not match Gesto-$version.dmg" >&2
    exit 1
}

[ -n "${GH_REPO:-}" ] || { echo "error: GH_REPO must be set (owner/name)" >&2; exit 3; }

# `gh release view <tag>` does not reliably find drafts, so list the releases (drafts are included for
# users with push access) and compare the tag names exactly. A failing listing is an error: it must
# not be mistaken for "no such release".
if ! existing=$(gh release list --limit 1000 --json tagName --jq '.[].tagName'); then
    echo "error: cannot list the releases of $GH_REPO" >&2
    exit 1
fi
if printf '%s\n' "$existing" | grep -F -x -q -- "$tag"; then
    echo "error: release $tag exists (draft or published); delete it first: gh release delete $tag --yes" >&2
    exit 1
fi

hash=$(cut -d' ' -f1 "$sum")
notes=$(mktemp)
trap 'rm -f "$notes"' EXIT
cat > "$notes" <<EOF
Gesto $version for macOS 14 or later, universal (Apple silicon and Intel).

**Not notarized.** Gesto is signed with the project's own certificate, not with an Apple Developer ID.
macOS blocks the first launch; see [First launch](https://github.com/$GH_REPO#first-launch).

SHA-256 of \`Gesto-$version.dmg\`: \`$hash\`
EOF

gh release create "$tag" "$dmg" "$sum" --draft --verify-tag --title "Gesto $version" \
    --notes-file "$notes" --generate-notes
