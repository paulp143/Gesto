-- Applies the window layout of the Gesto disk image (window size, icon size, icon positions,
-- background) through Finder, which stores it in .DS_Store on the mounted volume.
-- Usage: osascript dmg-layout.applescript <volume name> <app file name>
-- The numbers must match scripts/assets/make-dmg-background.swift (window 660x400 points).
on run argv
    set volumeName to item 1 of argv
    set appName to item 2 of argv
    tell application "Finder"
        tell disk volumeName
            open
            set current view of container window to icon view
            set toolbar visible of container window to false
            set statusbar visible of container window to false
            set the bounds of container window to {200, 120, 860, 520}
            set viewOptions to the icon view options of container window
            set arrangement of viewOptions to not arranged
            set icon size of viewOptions to 128
            set text size of viewOptions to 13
            set background picture of viewOptions to file ".background:background.png"
            set position of item appName of container window to {180, 190}
            set position of item "Applications" of container window to {480, 190}
            -- Do not close and reopen the window here: that dropped the icon size and the
            -- background from .DS_Store. Finder writes the settings after the update and the pause.
            update without registering applications
            delay 5
            close
        end tell
    end tell
end run
