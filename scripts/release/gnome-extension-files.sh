#!/bin/bash
# The files of the GNOME Shell extension that every package must hold, relative to its folder. Sourced by the
# packaging scripts; scripts/tests/test-build-linux.sh fails if this list and the sources differ. Tests do not ship.
# shellcheck disable=SC2034  # Used by the scripts that source this file.
gnome_extension_files=(
    metadata.json
    extension.js
    lib/connection.js
    lib/launcher.js
    lib/menus.js
    lib/overlay.js
    lib/reporter.js
    lib/selection.js
    lib/trigger.js
    lib/logic/focus.js
    lib/logic/geometry.js
    lib/logic/menu-state.js
    lib/logic/modifiers.js
    lib/logic/replay.js
    lib/logic/retirement.js
    lib/logic/selection-state.js
    lib/logic/trigger-state.js
    lib/logic/unredirect.js
    lib/logic/uri.js
    lib/logic/utf8-cut.js
    lib/logic/wire.js
)
