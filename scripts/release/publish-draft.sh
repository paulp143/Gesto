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
[ -n "$tag" ] && [ -n "$dir" ] || usage

tag_re='^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
[[ "$tag" =~ $tag_re ]] || { echo "error: tag '$tag' is not vX.Y.Z" >&2; exit 2; }
version=${tag#v}

verify_checksum() {
    local dir_path=$1 file_name=$2
    if command -v shasum >/dev/null 2>&1; then
        (cd "$dir_path" && shasum -a 256 -c "$file_name.sha256" >/dev/null)
    elif command -v sha256sum >/dev/null 2>&1; then
        (cd "$dir_path" && sha256sum -c "$file_name.sha256" >/dev/null)
    else
        echo "error: neither shasum nor sha256sum is available" >&2
        return 1
    fi
}

dmg="$dir/Gesto-$version.dmg"
sum="$dmg.sha256"
for file in "$dmg" "$sum"; do
    [ -f "$file" ] || { echo "error: $file not found" >&2; exit 1; }
done
verify_checksum "$dir" "Gesto-$version.dmg" || {
    echo "error: the checksum does not match Gesto-$version.dmg" >&2
    exit 1
}

assets=("$dmg" "$sum")
deb_notes=""
for deb in "$dir/gesto_${version}_"*.deb; do
    [ -e "$deb" ] || continue
    deb_name=$(basename "$deb")
    deb_sum="$deb.sha256"
    [ -f "$deb_sum" ] || { echo "error: $deb_sum not found" >&2; exit 1; }
    verify_checksum "$dir" "$deb_name" || {
        echo "error: the checksum does not match $deb_name" >&2
        exit 1
    }
    deb_hash=$(cut -d' ' -f1 "$deb_sum")
    assets+=("$deb" "$deb_sum")
    deb_notes+=$'\n'"SHA-256 of \`$deb_name\` (Linux (X11, amd64)): \`$deb_hash\`"
done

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

SHA-256 of \`Gesto-$version.dmg\`: \`$hash\`$deb_notes
EOF

gh release create "$tag" "${assets[@]}" --draft --verify-tag --title "Gesto $version" \
    --notes-file "$notes" --generate-notes
