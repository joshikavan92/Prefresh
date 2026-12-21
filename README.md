# Prefresh

Menu bar app that quits and relaunches System Settings so it shows fresh state
(new or removed profiles, managed settings, privacy changes), landing back on the page you were on.

## For users

- **Refresh:** popover button, **⌃⌥⌘R** anywhere, or open the app again (Spotlight/Finder/Dock)
- **Refresh when profiles change:** when a configuration profile is installed or removed, Settings refreshes by itself, but only if it is already open
- **Reopen on the same pane:** reads the Settings window title (Apple Events) and maps it to the pane extension ID
- **Deep refresh:** also restarts the Settings pane extension processes (only those, only the user's own)
- **Open fresh:** quick buttons and an All panes menu

## For admins

### Install
`dist/Prefresh-<version>.pkg` (Developer ID signed and notarized) installs:

| Path | What |
|---|---|
| `/Applications/Prefresh.app` | the app (non-relocatable) |
| `/Library/LaunchAgents/com.kavanjoshi.Prefresh.plist` | starts it at login for every user |
| `/usr/local/bin/prefresh` | CLI (symlink into the app) |

postinstall starts the app for the logged-in user straight away.

### Configuration profile (`admin/`)
- `Prefresh.mobileconfig`: sample profile with three payloads:
  - **Preferences** (domain `com.kavanjoshi.Prefresh`): keys below. Locked keys show a lock in the app.
  - **PPPC**: pre-approves Automation of System Settings, so users never see the Apple Events prompt
  - **Managed Login Items** (Team ID `L9GM633593`): the LaunchAgent can't be switched off and users get no "background item added" alert
- `com.kavanjoshi.Prefresh.json`: Jamf Pro custom schema (Application & Custom Settings)
- `ExtensionAttribute-Prefresh-version.sh`: Jamf extension attribute for the installed version

| Key | Type | Default | |
|---|---|---|---|
| `AutoRefreshOnProfileChange` | bool | true | refresh on profile install/remove, only if Settings is open |
| `ReopenSamePane` | bool | true | return to the same page |
| `DeepRefresh` | bool | false | restart pane extensions on every refresh |
| `HotKeyEnabled` | bool | true | ⌃⌥⌘R |
| `ShowMenuBarIcon` | bool | true | false = headless (shortcut, auto-refresh and CLI still work) |
| `FavouritePanes` | array of strings | 6 panes | pane IDs for the quick buttons |

### CLI / Jamf policies
```sh
prefresh                       # as root: refresh only if the user has Settings open
prefresh --pane com.apple.Profiles-Settings.extension   # open fresh on Device Management
prefresh --deep --always       # deep refresh, open Settings even if closed
```
Run as root it acts in the console user's session (`launchctl asuser`) and does nothing at the login window.
Typical use: a policy's "Files and Processes > Execute Command" right after a profile-related change.

URL scheme (Stream Deck, Shortcuts): `prefresh://refresh?ifRunning=1&deep=1`,
`prefresh://open/<pane id>`.

### Logging
```sh
log show --last 1h --info --predicate 'subsystem == "com.kavanjoshi.Prefresh"'
```

### How profile changes are detected
Darwin notifications `com.apple.ManagedConfiguration.profileListChanged`,
`com.apple.MCX._managementStatusChangedForDomains`, `com.apple.mcx.ManagedPreferencesChanged`,
plus a watch on `/Library/Managed Preferences`; debounced 2.5 s.

## Build
- `./build.sh` signs with Developer ID; `./build.sh --install` copies it into /Applications
- `./release.sh` builds the notarized pkg in `dist/` (`SKIP_NOTARIZE=1` to skip)
- `Prefresh --snapshot out.png [--dark]` renders the popover for screenshots
