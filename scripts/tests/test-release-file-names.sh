#!/bin/bash
# Keeps the release file names in the producers and in the update code that reads them in step (issue #273).
# Older Gesto versions look for exactly these names and sizes, so a change here breaks their update.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

root="$scripts_dir/.."
release="$root/scripts/release"

# Producers.
assert_file_contains "$release/make-dmg.sh" "dmg=\"\$output/Gesto-\$version.dmg\""
assert_file_contains "$release/make-zip.sh" "zip=\"\$output/Gesto-\$version.zip\""
assert_file_contains "$release/make-deb.sh" 'arch="amd64"'
assert_file_contains "$release/make-deb.sh" "deb_path=\"\$output/gesto_\${version}_\${arch}.deb\""
assert_file_contains "$release/make-linux-archive.sh" "top=\"gesto-\$version\""
assert_file_contains "$release/make-linux-archive.sh" "archive=\"\$output/gesto-\$version-linux-amd64.tar.gz\""
assert_file_contains "$release/publish-draft.sh" "dmg_name=\"Gesto-\$version.dmg\""
assert_file_contains "$release/publish-draft.sh" "zip_name=\"Gesto-\$version.zip\""
assert_file_contains "$release/publish-draft.sh" "deb_name=\"gesto_\${version}_amd64.deb\""
assert_file_contains "$release/publish-draft.sh" "archive_name=\"gesto-\${version}-linux-amd64.tar.gz\""
assert_file_contains "$release/publish-draft.sh" "archive_sum=\"\$archive.sha256\""
assert_file_contains "$release/publish-draft.sh" "archive_sig=\"\$archive.sig\""
assert_file_contains "$release/make-cask.sh" 'releases/download/v#{version}/Gesto-#{version}.dmg'
assert_file_contains "$root/.github/workflows/release.yml" "build/release/Gesto-\$VERSION.zip"
assert_file_contains "$root/.github/workflows/release.yml" "gesto-\$VERSION-linux-amd64.tar.gz"

# Consumers: the update code builds the same names from the validated version.
assert_file_contains "$root/GestoCore/Sources/GestoCore/ReleaseFeed.swift" '"Gesto-\(version).zip"'
assert_file_contains "$root/GestoCore/Sources/GestoCore/ReleaseFeed.swift" '"gesto-\(version)-linux-amd64.tar.gz"'
assert_file_contains "$root/GestoCore/Sources/GestoCore/ReleaseFeed.swift" 'linuxArchiveName(for: version) + ".sig"'
assert_file_contains "$root/GestoLinux/Sources/GestoLinuxKit/LinuxUpdateLayout.swift" '"gesto-\(version)"'
assert_file_contains "$root/GestoLinux/Sources/GestoLinuxKit/LinuxUpdatePaneModel.swift" 'gesto_\(version)_amd64.deb'

# Size caps: the scripts reject what the clients would reject (the Swift constants use underscores).
swift_value() { grep -E "static let $2 = " "$1" | sed -E 's/.*= ([0-9_]+).*/\1/' | tr -d '_'; }
feed="$root/GestoCore/Sources/GestoCore/ReleaseFeed.swift"
zip_cap=$(sed -nE 's/^max_bytes=([0-9]+)$/\1/p' "$release/verify-zip.sh")
linux_cap=$(sed -nE 's/^max_bytes=([0-9]+)$/\1/p' "$release/verify-linux-archive-content.sh")
check_cap() {
    if [ "$1" != "$2" ] || [ -z "$1" ]; then
        echo "FAIL: $3: script has '$1', ReleaseFeed has '$2'"
        failures=$((failures + 1))
    fi
}
check_cap "$zip_cap" "$(swift_value "$feed" maximumInstallArchiveBytes)" "verify-zip.sh max_bytes"
check_cap "$linux_cap" "$(swift_value "$feed" maximumLinuxArchiveBytes)" "verify-linux-archive-content.sh max_bytes"

finish
