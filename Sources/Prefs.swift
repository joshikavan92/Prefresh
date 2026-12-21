import Foundation
import os

let log = Logger(subsystem: "com.joshikavan.Prefresh", category: "app")

/// Preference keys. All of them can be set (and locked) with a configuration profile
/// for the domain com.joshikavan.Prefresh; see admin/ in the repo.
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
    private static let registered: Void = {
        migrateFromSettingsRefresh()
        UserDefaults.standard.register(defaults: defaults)
    }()

    /// One-time copy of the user's choices from earlier identities of this app.
    private static let legacyDomains = ["com.kavanjoshi.Prefresh", "com.kavanjoshi.SettingsRefresh"]

    private static func migrateFromSettingsRefresh() {
        let d = UserDefaults.standard
        guard !d.bool(forKey: "MigratedLegacyPrefs") else { return }
        for domain in legacyDomains {
            guard let old = UserDefaults(suiteName: domain) else { continue }
            for key in Pref.allCases.map(\.rawValue) where d.object(forKey: key) == nil {
                if let v = old.object(forKey: key) { d.set(v, forKey: key) }
            }
        }
        d.set(true, forKey: "MigratedLegacyPrefs")
    }

    var isManaged: Bool { UserDefaults.standard.objectIsForced(forKey: rawValue) }
    var bool: Bool { _ = Pref.registered; return UserDefaults.standard.bool(forKey: rawValue) }
    func set(_ value: Any) {
        guard !isManaged else { return }
        UserDefaults.standard.set(value, forKey: rawValue)
    }
}
