#!/bin/bash
# Creates the GitHub release for a tag as a draft with the disk image, the update archive for the in-app
# update, optional/required Linux .deb, and their checksums (issues #130, #173, #191, #209).
# Usage: publish-draft.sh --tag vX.Y.Z --dir DIR [--require-deb] [--require-linux-update]
# DIR must contain Gesto-X.Y.Z.dmg, Gesto-X.Y.Z.zip and their .sha256 files (plus gesto_X.Y.Z_amd64.deb and
# its .sha256 when present or when --require-deb is passed). With --require-linux-update it must also hold
# gesto-X.Y.Z-linux-amd64.tar.gz with its .sha256 and .sig, and all three are uploaded; without the flag the Linux
# archive is never uploaded, even if it is there: a release without a signature must not offer a self-install.
# Environment: GH_TOKEN, GH_REPO.
set -euo pipefail

usage() {
    echo "usage: publish-draft.sh --tag vX.Y.Z --dir DIR [--require-deb] [--require-linux-update]" >&2
    exit 2
}

compute_sha256() {
    local file_path=$1 out
    if command -v shasum >/dev/null 2>&1; then
        out=$(shasum -a 256 -- "$file_path")
    elif command -v sha256sum >/dev/null 2>&1; then
        out=$(sha256sum -- "$file_path")
    else
        echo "error: neither shasum nor sha256sum is available" >&2
        return 1
    fi
    printf '%s\n' "${out%% *}"
}

verify_and_read_checksum() {
    local dir_path=$1 file_name=$2 actual expected
    local target="$dir_path/$file_name"
    local sum_file="$target.sha256"
    if [ ! -f "$target" ] || [ -L "$target" ]; then
        echo "error: $target not found (or is a symlink)" >&2
        return 1
    fi
    if [ ! -f "$sum_file" ] || [ -L "$sum_file" ]; then
        echo "error: $sum_file not found (or is a symlink)" >&2
        return 1
    fi
    actual=$(compute_sha256 "$target") || return 1
    [[ "$actual" =~ ^[0-9a-f]{64}$ ]] || {
        echo "error: invalid SHA-256 digest computed for $file_name" >&2
        return 1
    }
    expected=$(cat -- "$sum_file") || return 1
    if [ "$expected" != "$actual  $file_name" ]; then
        echo "error: the checksum in $sum_file does not match $file_name" >&2
        return 1
    fi
    printf '%s\n' "$actual"
}

tag=""
dir=""
require_deb=0
require_linux_update=0
while [ $# -gt 0 ]; do
    case "$1" in
        --tag) [ $# -ge 2 ] || usage; tag=$2; shift 2 ;;
        --dir) [ $# -ge 2 ] || usage; dir=$2; shift 2 ;;
        --require-deb) require_deb=1; shift ;;
        --require-linux-update) require_linux_update=1; shift ;;
        *) usage ;;
    esac
done
if [ -z "$tag" ] || [ -z "$dir" ]; then usage; fi

tag_re='^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
[[ "$tag" =~ $tag_re ]] || { echo "error: tag '$tag' is not vX.Y.Z" >&2; exit 2; }
version=${tag#v}

dmg_name="Gesto-$version.dmg"
dmg="$dir/$dmg_name"
sum="$dmg.sha256"
hash=$(verify_and_read_checksum "$dir" "$dmg_name") || exit 1

# The update archive is what the in-app update downloads (issue #191); a release without it would leave
# every installed app on the release page.
zip_name="Gesto-$version.zip"
zip="$dir/$zip_name"
zip_hash=$(verify_and_read_checksum "$dir" "$zip_name") || exit 1

assets=("$dmg" "$sum" "$zip" "$zip.sha256")
deb_notes=""
header="Gesto $version for macOS 14 or later, universal (Apple silicon and Intel)."

deb_name="gesto_${version}_amd64.deb"
deb="$dir/$deb_name"
deb_sum="$deb.sha256"

for candidate in "$dir/gesto_${version}_"*.deb; do
    [ -e "$candidate" ] || [ -L "$candidate" ] || continue
    if [ "$(basename -- "$candidate")" != "$deb_name" ]; then
        echo "error: unexpected Linux package file: $candidate" >&2
        exit 1
    fi
done

if [ -e "$deb" ] || [ -L "$deb" ] || [ -e "$deb_sum" ] || [ -L "$deb_sum" ] || [ "$require_deb" -eq 1 ]; then
    deb_hash=$(verify_and_read_checksum "$dir" "$deb_name") || exit 1
    assets+=("$deb" "$deb_sum")
    header="Gesto $version for macOS 14+ (universal: Apple silicon and Intel) and Linux (X11 and Wayland, amd64)."
    deb_notes=$'\n'"SHA-256 of \`$deb_name\` (Linux, amd64): \`$deb_hash\`"
fi

# The Linux update archive (issue #209) and its signature. Files of another version in the folder are an error,
# like for the .deb; the archive is uploaded only when --require-linux-update asks for it, with its checksum and
# its signature together.
archive_name="gesto-${version}-linux-amd64.tar.gz"
archive="$dir/$archive_name"
archive_sum="$archive.sha256"
archive_sig="$archive.sig"
linux_update_notes=""

for candidate in "$dir"/gesto-*-linux-amd64.tar.gz*; do
    [ -e "$candidate" ] || [ -L "$candidate" ] || continue
    case "$(basename -- "$candidate")" in
        "$archive_name" | "$archive_name.sha256" | "$archive_name.sig") ;;
        *)
            echo "error: unexpected Linux update file: $candidate" >&2
            exit 1
            ;;
    esac
done

if [ "$require_linux_update" -eq 1 ]; then
    archive_hash=$(verify_and_read_checksum "$dir" "$archive_name") || exit 1
    if [ ! -f "$archive_sig" ] || [ -L "$archive_sig" ] || [ ! -s "$archive_sig" ]; then
        echo "error: $archive_sig not found, empty, or a symlink" >&2
        exit 1
    fi
    assets+=("$archive" "$archive_sum" "$archive_sig")
    linux_update_notes=$'\n'"SHA-256 of \`$archive_name\` (Linux in-app update, signed): \`$archive_hash\`"
fi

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

notes=$(mktemp)
trap 'rm -f "$notes"' EXIT
cat > "$notes" <<EOF
$header

**macOS (not notarized):** Gesto is signed with the project's own certificate, not with an Apple Developer ID.
macOS blocks the first launch; see [First launch](https://github.com/$GH_REPO#first-launch).

SHA-256 of \`$dmg_name\`: \`$hash\`
SHA-256 of \`$zip_name\` (in-app update): \`$zip_hash\`$deb_notes$linux_update_notes
EOF

gh release create "$tag" "${assets[@]}" --draft --verify-tag --title "Gesto $version" \
    --notes-file "$notes" --generate-notes
