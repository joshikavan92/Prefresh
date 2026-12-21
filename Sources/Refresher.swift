import AppKit
import Foundation

/// Knows how to quit and relaunch System Settings, optionally on the same pane.
@MainActor
final class Refresher: ObservableObject {
    static let settingsBundleID = "com.apple.systempreferences"

    struct Pane: Identifiable, Hashable {
        let id: String      // e.g. com.apple.Profiles-Settings.extension
        let name: String    // e.g. Device Management
        let executable: String?
    }

    enum Phase: Equatable { case idle, quitting, relaunching, done(String), failed(String) }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var lastRefresh: Date?
    @Published private(set) var panes: [Pane] = []

    @Published var reopenSamePane: Bool { didSet { defaults.set(reopenSamePane, forKey: "reopenSamePane") } }
    @Published var hardRefresh: Bool { didSet { defaults.set(hardRefresh, forKey: "hardRefresh") } }

    private let defaults = UserDefaults.standard
    private var byName: [String: Pane] = [:]

    /// Shortcuts shown in the popover. Profiles first: the usual reason to refresh.
    static let favouriteIDs = [
        "com.apple.Profiles-Settings.extension",
        "com.apple.settings.PrivacySecurity.extension",
        "com.apple.Software-Update-Settings.extension",
        "com.apple.LoginItems-Settings.extension",
        "com.apple.Network-Settings.extension",
        "com.apple.Users-Groups-Settings.extension",
    ]

    init() {
        defaults.register(defaults: ["reopenSamePane": true, "hardRefresh": false])
        reopenSamePane = defaults.bool(forKey: "reopenSamePane")
        hardRefresh = defaults.bool(forKey: "hardRefresh")
        loadCatalog()
    }

    var isBusy: Bool { phase == .quitting || phase == .relaunching }
    var isSettingsRunning: Bool { !runningSettings().isEmpty }
    var favourites: [Pane] { Self.favouriteIDs.compactMap { id in panes.first { $0.id == id } } }

    // MARK: Catalog

    /// Reads every Settings pane extension so a window title can be mapped back to a pane ID.
    private func loadCatalog() {
        var found: [Pane] = []
        let dirs = ["/System/Library/ExtensionKit/Extensions", "/Library/ExtensionKit/Extensions"]
        for dir in dirs {
            let urls = (try? FileManager.default.contentsOfDirectory(
                at: URL(fileURLWithPath: dir), includingPropertiesForKeys: nil)) ?? []
            for url in urls where url.pathExtension == "appex" {
                guard let b = Bundle(url: url), let id = b.bundleIdentifier,
                      let attrs = b.infoDictionary?["EXAppExtensionAttributes"] as? [String: Any],
                      attrs["EXExtensionPointIdentifier"] as? String == "com.apple.Settings.extension.ui"
                else { continue }
                let name = (b.localizedInfoDictionary?["CFBundleDisplayName"]
                            ?? b.infoDictionary?["CFBundleDisplayName"]
                            ?? b.infoDictionary?["CFBundleName"]) as? String ?? id
                found.append(Pane(id: id, name: Self.fixups[id] ?? name, executable: b.executablePath))
            }
        }
        panes = found.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        byName = Dictionary(found.map { (Self.normalise($0.name), $0) }, uniquingKeysWith: { a, _ in a })
    }

    /// Extensions whose bundle name differs from the title System Settings shows.
    private static let fixups = [
        "com.apple.Battery-Settings.extension": "Battery",
        "com.apple.HeadphoneSettings": "Headphones",
    ]

    private static func normalise(_ s: String) -> String {
        s.replacingOccurrences(of: "\u{2011}", with: "-").lowercased()
            .trimmingCharacters(in: .whitespaces)
    }

    // MARK: Refresh

    func refresh() {
        guard !isBusy else { return }
        Task { await performRefresh(target: nil) }
    }

    /// Quits Settings (if open) and lands on the given pane.
    func open(_ pane: Pane) {
        guard !isBusy else { return }
        Task { await performRefresh(target: pane.id) }
    }

    private func performRefresh(target: String?) async {
        var paneID = target
        var paneName = target.flatMap { id in panes.first { $0.id == id }?.name }

        if paneID == nil, reopenSamePane, let title = currentWindowTitle() {
            if let pane = byName[Self.normalise(title)] {
                paneID = pane.id
                paneName = pane.name
            }
        }

        phase = .quitting
        let quit = await quitSettings()
        if hardRefresh { killPaneExtensions() }
        guard quit else {
            phase = .failed("System Settings would not quit")
            return
        }

        phase = .relaunching
        try? await Task.sleep(for: .milliseconds(hardRefresh ? 600 : 250))
        let ok = launch(paneID: paneID)
        lastRefresh = Date()
        phase = ok ? .done(paneName ?? "System Settings") : .failed("Could not relaunch System Settings")

        try? await Task.sleep(for: .seconds(3))
        if case .done = phase { phase = .idle }
        if case .failed = phase { phase = .idle }
    }

    private func runningSettings() -> [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: Self.settingsBundleID)
    }

    /// Title of the front Settings window, e.g. "Device Management". Never launches Settings.
    private func currentWindowTitle() -> String? {
        guard isSettingsRunning else { return nil }
        let src = "tell application id \"\(Self.settingsBundleID)\" to get name of window 1"
        var err: NSDictionary?
        let result = NSAppleScript(source: src)?.executeAndReturnError(&err)
        if let err { NSLog("SettingsRefresh: window title unavailable: \(err)") }
        return result?.stringValue
    }

    private func quitSettings() async -> Bool {
        let apps = runningSettings()
        guard !apps.isEmpty else { return true }
        apps.forEach { $0.terminate() }
        for _ in 0..<30 where !apps.allSatisfy(\.isTerminated) {
            try? await Task.sleep(for: .milliseconds(100))
        }
        if !apps.allSatisfy(\.isTerminated) {
            apps.forEach { $0.forceTerminate() }
            for _ in 0..<20 where !apps.allSatisfy(\.isTerminated) {
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        return apps.allSatisfy(\.isTerminated)
    }

    /// Stops this user's running Settings pane extensions so they reload fresh state.
    /// Only touches executables of Settings pane extensions, nothing else in ExtensionKit.
    private func killPaneExtensions() {
        let paths = Set(panes.compactMap(\.executable))
        let ps = Process()
        ps.executableURL = URL(fileURLWithPath: "/bin/ps")
        ps.arguments = ["-x", "-U", "\(getuid())", "-o", "pid=,comm="]
        let pipe = Pipe()
        ps.standardOutput = pipe
        guard (try? ps.run()) != nil else { return }
        let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        ps.waitUntilExit()
        for line in out.split(separator: "\n") {
            let parts = line.trimmingCharacters(in: .whitespaces).split(separator: " ", maxSplits: 1)
            guard parts.count == 2, let pid = pid_t(parts[0]), paths.contains(String(parts[1])) else { continue }
            kill(pid, SIGTERM)
        }
    }

    private func launch(paneID: String?) -> Bool {
        if let paneID, let url = URL(string: "x-apple.systempreferences:\(paneID)") {
            return NSWorkspace.shared.open(url)
        }
        guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.settingsBundleID)
        else { return false }
        NSWorkspace.shared.openApplication(at: appURL, configuration: .init())
        return true
    }
}
