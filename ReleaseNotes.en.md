# What's New in Gesto

## 1.8.0

### New
- (macOS only) You can set a second trigger, for example for the trackpad. Both triggers are active at the same time and perform the same gestures. It is off by default and is found in General › Gestures
- (macOS only) New trigger “hold ⌃⌥”: hold the keys, move one finger or the mouse, release. No click needed

### Fixed
- (macOS only) A shortcut such as ⌃⌥← now cancels the stroke of a modifier trigger and reaches the app instead of performing a gesture

## 1.7.0

### New
- (macOS only) Safari, Chrome and Firefox now have browser gestures and a function menu, as Brave already did
- (Linux only) Chrome now has browser gestures and a function menu, and Firefox has a function menu
- In the Apps tab, the browsers sit in their own group "Browser". It stays closed until you open it or select a browser
- Own app profiles can be set up like a browser with the switch "Treat as Browser". Your own gestures take precedence, and the profile can still be renamed and deleted
- (macOS only) You create a new gesture in a single dialog: draw it or build it with arrow buttons, then choose an action or record a keyboard shortcut. A gesture that is already in use can be replaced there

### Improved
- (macOS only) In the Apps tab, bundled profiles appear only if their app is installed or the profile was changed
- In Safari, Chrome and Firefox, ↑← and ↑→ now switch tabs instead of undo and redo. In Safari, ←↑ also reloads the page instead of renaming
- A profile of your own for Safari, Chrome or Firefox that you created before is kept: your gestures come first, and the bundled profile fills the free gestures
- You now pick the line color directly, without turning off the accent color first. Width and color can be reset separately
- (macOS only) While the quit confirmation is on, its gesture cannot be assigned to any other action, not even in app profiles
- (macOS only) The expandable sections in the Apps tab, under Appearance › Line › Advanced and under Details in About, also open when you click the heading, not only the arrow
- Chrome and Firefox have not been tested yet, neither on the Mac nor on Linux. Brave and Safari have been checked on the Mac

### Fixed
- (macOS only) The last entry in the Search Menu tab was cut off, as were entries of long lists in the Blocked tab

## 1.6.0

### Improved
- (macOS only) The statistics no longer count websites. Gesto removes stored domains at the next start, the counts stay
- (macOS only) The browser title in Gesto Wrapped now counts all gestures in Safari, Chrome and Brave

### Fixed
- When scribbling for a long time, the line shrank and became angular. Reversals and corners now stay much longer
- In tight turns the arrow disappeared for a moment or changed the line. It now lies on the line and turns with it
- (Linux only) With the GNOME extension, the beginning of long strokes disappeared. The fixes take effect there after you log out and back in once

## 1.5.0

### New
- (Linux only) You can now add gestures in the settings: in the Gestures tab and in every app profile with "Add Gesture", with an action or a key combination of your own
- (Linux only) Gestures can be drawn with the mouse in the dialog, with any mouse button
- (Linux only) Edit, reset and delete app profiles in the Apps tab. Create a new one with "Add App" from the installed programs, under X11 also from the open windows
- (Linux only) The line shows an arrow at its tip and can glow. The arrow is on, the glow is off; both are under Appearance › Line › Advanced. The glow needs noticeably more processing power. With the GNOME extension, the arrow appears after you log out and back in once

### Improved
- (Linux only) The settings tabs are in the same order as on the Mac, and the Websites tab is now called Blocked
- (Linux only) Removed default gestures stay in the list and can be restored
- (Linux only) While a dialog of the settings is open, the trigger starts no gestures

### Fixed
- (Linux only) If you changed a default gesture and then reset the new row, the action was lost without showing up anywhere
- (Linux only) On small screens the bottom of the settings window was cut off

## 1.4.0

### New
- Gesto now supports Wayland with GNOME 46, for example on Zorin OS 18. Turn on the included extension in General › GNOME Extension, then log out and back in once (Linux only)
- With the extension, app profiles, HUD, line, help bar, function menu and Search Menu work under Wayland as they do under X11. Without it, right-click and drag still works, with the same gestures in all apps (Linux only)
- Custom triggers work under Wayland too: a mouse button with modifier keys, a single key, and modifier keys alone. Triggers with the Super key are not available there yet (Linux only)
- Under Wayland the Search Menu reads only selected text and never the clipboard. The text stays on your device until you click a web search (Linux only)
- You can now turn gestures off on individual websites on Linux too: in the new Websites tab, under X11 and under Wayland with GNOME. Chromium browsers are detected; Brave is tested. This is off by default (Linux only)
- Website blocking needs the accessibility services of the desktop. If they are off, Gesto asks first, and turns them off again when you turn the blocking off. Only the host and path of the page are read, and none of it is stored. Restart the browser once afterwards (Linux only)

### Improved
- With a key as the trigger, every action runs if you keep the modifier key held and draw several gestures in a row (Linux only)

### Fixed
- With a key or modifier keys as the trigger, the action only ran at the next mouse movement if the mouse was at rest when you released the key (Linux only)
- With a key or modifier keys as the trigger, the HUD and the line were missing (Linux only)
- If Gesto was paused in the middle of a gesture, the HUD and the line stayed on screen (Linux only)

## 1.3.0

### New
- The ↓→↓ gesture opens a menu at the pointer with functions of the frontmost app, for example "Reply" in Mail or "New Folder" in Finder. You can switch it off in the Gestures tab
- Mail, Finder, VS Code and Brave come with menu entries and icons. For other apps with a profile, the menu shows the profile's shortcuts

## 1.2.0

### Improved
- The tutorial starts with the arrow to the right. The "any gesture" exercise is removed (macOS only)
- In the tutorial, the exercise circle and the checklist show each gesture as a symbol, like the display while you draw a gesture, instead of arrow text (macOS only)

## 1.1.1

### Improved
- The Tolerance slider now snaps gently to "low", "medium" and "high" while you drag it, with a click on the trackpad. This makes the default value 20 easier to hit. Between the steps the slider still moves freely, and the field next to it sets any value (macOS only)

### Fixed
- In Appearance › Recognition the Tolerance slider sat only in the right half of its row, so "low", "medium" and "high" did not line up below it. The slider now fills the full width (macOS only)

## 1.1.0

### New
- The trail shows an arrow at its tip in the line color that follows your movement, so you see the direction of the gesture while you draw it (macOS only)
- The trail can glow softly; turn it on in Appearance › Line › Advanced (macOS only)
- In Appearance › Line › Advanced you can turn the glow and the arrow on and off and set the arrow size (macOS only)

### Improved
- While you draw a gesture, short gestures appear as a symbol with the action name next to it, so "up, then left" no longer reads like "left and up" (macOS only)

## 1.0.1

### Fixed
- The Search Menu now reads selected text in Brave and other Chromium browsers, and in Electron apps such as Obsidian, Claude and VS Code. To do this, Gesto turns on the accessibility support of these apps as soon as you open them, as long as the Search Menu can be used. This lasts until the app quits (macOS only)
- Side effects of this change: VS Code may show "Screen Reader Optimized". You can turn it off in the VS Code settings by setting "editor.accessibilitySupport" to "off". Window managers may move and resize Brave and Chrome windows more slowly or without animation (macOS only)
- If Gesto cannot clearly identify an input field, it treats the field like a password field and does not read the selection. Password fields still never appear in the log (macOS only)

## 1.0.0

### Improved
- Gesto 1.0: profiles, settings and the default gestures are now stable. A change that breaks existing bindings only comes with a new major version

## 0.7.0

### New
- Gesto is now available in English. By default the language follows the system: German if the system language is German, otherwise English. Under General › Language you can set it to "Deutsch" or "English". The change takes effect after Gesto restarts, and a button restarts it right away (macOS and Linux)
- What's new appears in the language of the interface (macOS and Linux)
- Gesto Wrapped stays in English in both languages (macOS only)

## 0.6.0

### New
- Custom trigger for gestures: in General › Gestures › Trigger, choose "Custom Trigger …" and press the key you want. You can use a mouse button (including the side buttons), a mouse button with modifier keys, a single key such as F13, or a combination of modifier keys alone (macOS and Linux)
- Custom triggers warn you when they resemble a system function, such as ⌃ + left click on the Mac or Alt + left click on Linux. You can still choose them
- On Linux (X11) you can now also use the middle click, ⌥, ⌃ or ⇧ with a left click, and all custom triggers. On Wayland it stays at right-click and drag, and Gesto tells you so

### Improved
- The tutorial and hints name the trigger you chose

## 0.5.0

### New
- Profile for Apple Mail with eight gestures, keyboard shortcuts only: ←↑ checks for new messages, →↑ writes a new message, ←↓ and →↓ reply, ↓← forwards, ↑←↓ archives, ↓→↑ moves the message to the Trash without asking (the Trash is not emptied) and ↓←↓ marks as read or unread (macOS only)
- The trigger for gestures can be chosen in General: right-click and drag (default), middle-click and drag, or ⌥, ⌃ or ⇧ with a left click and drag. A click without a gesture is replayed with the chosen trigger (macOS only)

### Improved
- Keyboard shortcuts in profiles and custom shortcuts can use ⌘⌫ and ⌃⌫

## 0.4.0

### New
- Gesto Wrapped: a look back at your gestures over the year, on your Mac only. "Your 2027 Wrapped" appears in the status menu as soon as there is data for the year. Wrapped shows your top gestures, the time you saved, your most used apps, a monthly overview, a title for your gesture style and tips for gestures you have never used. You can save the summary as an image (macOS only)
- On December 1, a notification reminds you of your Gesto Wrapped. Gesto asks for permission for it once, starting in November (macOS only)

## 0.3.0

### New
- Gesto now starts without a terminal: through the new "Gesto" entry in the applications menu, or with "Start" under Settings › General, which now also shows whether Gesto is running (Linux only)

## 0.2.0

### New
- What's new in the app: after an update, Gesto shows the new features once. In the "About Gesto" tab, "What's New" opens the full history (macOS and Linux)

## 0.1.2

### New
- New "About Gesto" tab with the version, links to report a bug or a security issue and to the project page, and a short privacy note

## 0.1.1

### Fixed
- After "Install and Restart", Gesto no longer hangs during an update. If you update from v0.0.8 to v0.1.0, choose "Quit" in the status menu once; the new version then starts by itself (macOS only)

## 0.1.0

### New
- The search menu for selected text is now available on Linux (X11) too

## 0.0.9

### New
- Search menu for selected text: a gesture opens a menu with search engines, files and Spotlight (macOS only)

### Fixed
- When in doubt, the search menu does nothing and cancels (macOS only)

## 0.0.8

### New
- Local statistics for Gesto Wrapped: Gesto counts on your Mac which gesture triggers which action in which app. It stores no times and no addresses, and nothing leaves the Mac. As long as websites are listed under "Blocked", Gesto also counts the domain of the page. Counting is on by default and can be turned off and deleted under General › Statistics (macOS only)

## 0.0.7

### New
- Gesto checks for new versions on Linux. With an installation in the home folder, the update can be installed right in the settings; the .deb package only shows the hint to update with apt (Linux only)

## 0.0.6

### Fixed
- The Homebrew installation (cask) is fixed (macOS only)

## 0.0.5

### New
- Updates can be installed in the app: Gesto downloads the new version only when you press "Install Now" (macOS only)
