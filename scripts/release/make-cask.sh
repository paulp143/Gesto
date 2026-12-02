#!/bin/bash
# Writes the Homebrew cask for a published release (issue #135).
# Usage: make-cask.sh --version X.Y.Z --checksum-file FILE --output FILE
# FILE is the Gesto-X.Y.Z.dmg.sha256 written by checksum.sh. The output folder is created if needed.
set -euo pipefail

usage() {
    echo "usage: make-cask.sh --version X.Y.Z --checksum-file FILE --output FILE" >&2
    exit 2
}

version=""
checksum_file=""
output=""
while [ $# -gt 0 ]; do
    case "$1" in
    --version) [ $# -ge 2 ] || usage; version=$2; shift 2 ;;
    --checksum-file) [ $# -ge 2 ] || usage; checksum_file=$2; shift 2 ;;
    --output) [ $# -ge 2 ] || usage; output=$2; shift 2 ;;
    *) usage ;;
    esac
done
if [ -z "$version" ] || [ -z "$checksum_file" ] || [ -z "$output" ]; then usage; fi

version_re='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
[[ "$version" =~ $version_re ]] || { echo "error: version '$version' is not X.Y.Z" >&2; exit 2; }

[ -f "$checksum_file" ] || { echo "error: checksum file '$checksum_file' not found" >&2; exit 2; }
[ "$(wc -l <"$checksum_file" | tr -d ' ')" = 1 ] || {
    echo "error: checksum file must have exactly one line" >&2
    exit 2
}
line=$(cat "$checksum_file")
line_re="^([0-9a-f]{64})  Gesto-${version//./\\.}\\.dmg\$"
[[ "$line" =~ $line_re ]] || {
    echo "error: checksum file is not '<64 hex>  Gesto-$version.dmg'" >&2
    exit 2
}
hash=${BASH_REMATCH[1]}

mkdir -p "$(dirname "$output")"
cat >"$output" <<CASK
cask "gesto" do
  version "$version"
  sha256 "$hash"

  url "https://github.com/paulp143/Gesto/releases/download/v#{version}/Gesto-#{version}.dmg"
  name "Gesto"
  desc "System-wide mouse gestures"
  homepage "https://github.com/paulp143/Gesto"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true

  depends_on macos: :sonoma

  app "Gesto.app"

  uninstall quit: "com.gesto.app"

  zap trash: [
    "~/Library/Preferences/com.gesto.app.plist",
    "~/Library/Preferences/com.paulp143.gesto.plist",
    "~/Library/Saved Application State/com.gesto.app.savedState",
  ]

  caveats <<~EOS
    Gesto is not notarized. macOS blocks the first launch:
      1. Open Gesto once and close the warning.
      2. Open System Settings > Privacy & Security and click "Open Anyway".
      3. Grant Accessibility access when Gesto asks.
    Full guide: https://github.com/paulp143/Gesto#first-launch
    The Accessibility entry is not removed by "brew uninstall --zap";
    remove it in System Settings > Privacy & Security > Accessibility.
  EOS
end
CASK
echo "wrote $output"
