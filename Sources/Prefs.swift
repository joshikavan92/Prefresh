import Foundation
import os

let log = Logger(subsystem: "com.kavanjoshi.SettingsRefresh", category: "app")

/// Preference keys. All of them can be set (and locked) with a configuration profile
/// for the domain com.kavanjoshi.SettingsRefresh; see admin/ in the repo.
enum Pref: String, CaseIterable {
    case reopenSamePane = "ReopenSamePane"                 // Bool, default true
    case deepRefresh = "DeepRefresh"                       // Bool, default false
    case autoRefreshOnProfileChange = "AutoRefreshOnProfileChange" // Bool, default true
    case hotKeyEnabled = "HotKeyEnabled"                   // Bool, default true
    case showMenuBarIcon = "ShowMenuBarIcon"               // Bool, default true
    case favouritePanes = "FavouritePanes"                 // [String] of pane IDs

    static let defaults: [String: Any] = [
        Pref.reopenSamePane.rawValue: true,
        Pref.deepRefresh.rawValue: false,
        Pref.autoRefreshOnProfileChange.rawValue: true,
        Pref.hotKeyEnabled.rawValue: true,
        Pref.showMenuBarIcon.rawValue: true,
    ]

    /// Registered lazily on first access, so property initialisers anywhere see the defaults.
    private static let registered: Void = UserDefaults.standard.register(defaults: defaults)

    var isManaged: Bool { UserDefaults.standard.objectIsForced(forKey: rawValue) }
    var bool: Bool { _ = Pref.registered; return UserDefaults.standard.bool(forKey: rawValue) }
    func set(_ value: Any) {
        guard !isManaged else { return }
        UserDefaults.standard.set(value, forKey: rawValue)
    }
}
