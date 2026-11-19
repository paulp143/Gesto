#!/bin/bash
# Selects the newest installed Xcode 26 on GitHub runners (issues #38, #39, #128).
# The app references NSGlassEffectView (behind `#available(macOS 26, *)`), so it needs the
# macOS 26 SDK even when the tests run on macOS 15.
set -euo pipefail

xcode=$(ls -d /Applications/Xcode_26*.app 2>/dev/null | sort -V | tail -1 || true)
if [ -n "$xcode" ]; then sudo xcode-select -s "$xcode"; fi
xcodebuild -version
