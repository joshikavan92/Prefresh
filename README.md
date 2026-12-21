# Settings Refresh

Menu bar app that quits and relaunches System Settings so it shows fresh state
(new or removed profiles, managed settings, privacy changes), landing back on the page you were on.

- Refresh: popover button, ⌃⌥⌘R anywhere, opening the app again, or `open settingsrefresh://refresh`
- Open a pane fresh: `open settingsrefresh://open/com.apple.Profiles-Settings.extension`
- Deep refresh: also restarts the Settings pane extension processes (only those, only yours)
- Same-pane: reads the Settings window title via Apple Events and maps it to the pane extension ID

Build: `./build.sh` (signs with Developer ID) or `./build.sh --install` to copy into /Applications.
