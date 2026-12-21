<p align="center">
  <img src="docs/icon.png" width="160" alt="Prefresh icon">
</p>

<h1 align="center">Prefresh</h1>

<p align="center">
  <b>System Settings, refreshed.</b><br>
  A tiny menu bar app for Mac admins who are tired of quitting System Settings to see what just changed.
</p>

<p align="center">
  macOS 14+ · Apple silicon & Intel · Developer ID signed & notarized · MDM-configurable
</p>

<p align="center">
  <a href="../../releases/latest"><b>⬇︎ Download the latest signed pkg</b></a>
</p>

---

## Sound familiar?

You're an admin. You've just scoped a configuration profile in Jamf (or Intune, Kandji, Mosyle…).
The Mac says it's installed. You open **System Settings → General → Device Management** to check…

…and it's not there.

So you do the ritual. **⌘Q.** Reopen System Settings. Click **General**. Scroll. Click
**Device Management**. *There it is.* Five minutes later you push a change to the PPPC profile, and you do it
all again. Then a Login Items payload. Then a restriction. Then the user on the Zoom call says
*"I don't see it"*, and you walk them through the same ritual, slowly, over a screen share.

System Settings doesn't reliably refresh itself when profiles and managed preferences change. Every Mac
admin has quit and reopened it hundreds of times.

**Prefresh does that for you, and puts you back on the exact page you were looking at.**

<p align="center">
  <img src="docs/popover-light.png" width="360" alt="Prefresh menu bar window">
  &nbsp;&nbsp;
  <img src="docs/popover-dark.png" width="360" alt="Prefresh in dark mode">
</p>

## What it does

| | |
|---|---|
| 🔄 **One-key refresh** | Press **⌃⌥⌘R** anywhere (or click the menu bar icon). Settings quits and comes back on the **same pane**: Device Management stays Device Management. |
| 🛰 **Refreshes when profiles change** | Prefresh listens for the system's own profile-change signals. When a profile lands or is removed and Settings is open, it refreshes by itself. If Settings is closed, it does nothing. It never pops windows on your users. |
| ⭐️ **Favourites** | One click opens Device Management, Privacy & Security, Software Update and more, freshly loaded. Choose your own and drag to reorder. |
| 🧹 **Deep refresh** | For stubborn panes: also restarts the extension processes behind each Settings page. |
| 🏢 **Built for fleets** | Every option can be set and locked by MDM. CLI for policies. Headless mode. Signed, notarized pkg. |

<p align="center">
  <img src="docs/favourites.png" width="360" alt="Editing favourites">
</p>

## For admins

### Deploy
Upload `Prefresh-<version>.pkg` (Developer ID signed and notarized) to your MDM. It installs:

| Path | |
|---|---|
| `/Applications/Prefresh.app` | the app (non-relocatable) |
| `/Library/LaunchAgents/com.joshikavan.Prefresh.plist` | starts Prefresh at login for every user |
| `/usr/local/bin/prefresh` | command-line tool |

Then scope **`admin/Prefresh.mobileconfig`**, a ready-made profile with three payloads:

- **Preferences** for `com.joshikavan.Prefresh`: your defaults, locked if you like (users see a 🔒)
- **PPPC (Privacy Preferences Policy Control)**: pre-approves Automation of System Settings, so users never see a permission prompt
- **Managed Login Items** (Team ID `L9GM633593`): Prefresh can't be switched off and users get no "background item added" alert

Using Jamf Pro? Paste **`admin/com.joshikavan.Prefresh.json`** into *Application & Custom Settings → Custom Schema*
for a point-and-click UI, and add **`admin/ExtensionAttribute-Prefresh-version.sh`** to report installed versions.

### Preferences

| Key | Type | Default | |
|---|---|---|---|
| `AutoRefreshOnProfileChange` | bool | `true` | refresh when profiles change, only if Settings is open |
| `ReopenSamePane` | bool | `true` | come back to the same page |
| `DeepRefresh` | bool | `false` | restart pane extensions on every refresh |
| `HotKeyEnabled` | bool | `true` | ⌃⌥⌘R shortcut |
| `ShowMenuBarIcon` | bool | `true` | `false` = headless (shortcut, auto-refresh and CLI still work) |
| `FavouritePanes` | array | 6 panes | pane IDs for the quick buttons; set it to lock the list |

### Command line
Safe to run as **root** from a policy: it acts in the logged-in user's session and stays quiet at the login window.

```sh
prefresh                                            # refresh if the user has Settings open
prefresh --pane com.apple.Profiles-Settings.extension   # open Device Management, freshly loaded
prefresh --deep --always                            # deep refresh, open Settings even if closed
```

A handy pattern: add `prefresh` as the last step of any policy that changes profiles, so the user
(or you, on a screen share) sees the change immediately.

### URL scheme
Stream Deck, Shortcuts, Raycast, anything that can open a URL:

```
prefresh://refresh
prefresh://refresh?ifRunning=1&deep=1
prefresh://open/com.apple.settings.PrivacySecurity.extension
```

### Logs
```sh
log show --last 1h --info --predicate 'subsystem == "com.joshikavan.Prefresh"'
```

<details>
<summary><b>Useful pane IDs</b></summary>

| Pane | ID |
|---|---|
| Device Management | `com.apple.Profiles-Settings.extension` |
| Privacy & Security | `com.apple.settings.PrivacySecurity.extension` |
| Software Update | `com.apple.Software-Update-Settings.extension` |
| Login Items & Extensions | `com.apple.LoginItems-Settings.extension` |
| Network | `com.apple.Network-Settings.extension` |
| Users & Groups | `com.apple.Users-Groups-Settings.extension` |
| General | `com.apple.systempreferences.GeneralSettings` |
| Sharing | `com.apple.Sharing-Settings.extension` |

Prefresh's **All panes** menu lists every pane installed on the Mac.
</details>

## How it works

- **Same pane:** asks System Settings for its front window title over Apple Events, then matches it to the
  pane's extension using the localized names in `/System/Library/ExtensionKit/Extensions`. It reopens
  with `x-apple.systempreferences:<pane id>`. (On macOS 27 the scripting `current pane` property is broken,
  but the window title works.)
- **Profile changes:** Darwin notifications `com.apple.ManagedConfiguration.profileListChanged`,
  `com.apple.MCX._managementStatusChangedForDomains` and `com.apple.mcx.ManagedPreferencesChanged`, plus
  a watch on `/Library/Managed Preferences`, debounced so a burst of changes means one refresh.
- **Deep refresh:** stops only the current user's Settings pane extensions, nothing else.
- **No Accessibility or Screen Recording permission needed.** The global shortcut uses the classic
  Carbon hotkey API, so the only permission is Automation of System Settings (pre-approvable by PPPC).

## Build from source

```sh
./build.sh             # universal app, Developer ID signed → build/Prefresh.app
./build.sh --install   # …and copy to /Applications
./release.sh           # signed + notarized pkg → dist/   (SKIP_NOTARIZE=1 to skip)
```

The icon is drawn in code (`Sources/IconArt.swift`), and the menu bar glyph uses the same geometry, so they always match.

---

<p align="center"><sub>Made by a Mac admin who quit System Settings one too many times.</sub></p>
