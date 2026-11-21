#!/bin/bash
# Selects the newest installed Xcode 26 on GitHub runners (issues #38, #39, #128).
# The app references NSGlassEffectView (behind `#available(macOS 26, *)`), so it needs the
# macOS 26 SDK even when the tests run on macOS 15.
set -euo pipefail

xcode=$(find /Applications -maxdepth 1 -name 'Xcode_26*.app' | sort -V | tail -1 || true)
if [ -n "$xcode" ]; then sudo xcode-select -s "$xcode"; fi
xcodebuild -version
