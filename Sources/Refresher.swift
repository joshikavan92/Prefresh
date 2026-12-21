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

    /// One refresh request, from the UI, hotkey, URL/CLI or the profile watcher.
    struct Request {
        var pane: String? = nil       // open this pane instead of the current one
        var ifRunning = false         // do nothing when Settings is closed
        var deep: Bool? = nil         // override the DeepRefresh preference
        var reason = "manual"
    }

    enum Phase: Equatable { case idle, quitting, relaunching, done(String), skipped(String), failed(String) }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var lastRefresh: Date?
    @Published private(set) var lastAutoRefresh: Date?
    @Published private(set) var panes: [Pane] = []

    @Published var reopenSamePane = Pref.reopenSamePane.bool { didSet { Pref.reopenSamePane.set(reopenSamePane) } }
    @Published var deepRefresh = Pref.deepRefresh.bool { didSet { Pref.deepRefresh.set(deepRefresh) } }
    @Published var autoRefresh = Pref.autoRefreshOnProfileChange.bool {
        didSet { Pref.autoRefreshOnProfileChange.set(autoRefresh) }
    }

    private var byName: [String: Pane] = [:]
    private var watcher: ProfileWatcher?

    static let defaultFavouriteIDs = [
        "com.apple.Profiles-Settings.extension",
        "com.apple.settings.PrivacySecurity.extension",
        "com.apple.Software-Update-Settings.extension",
        "com.apple.LoginItems-Settings.extension",
        "com.apple.Network-Settings.extension",
        "com.apple.Users-Groups-Settings.extension",
    ]

    init() {
        loadCatalog()
        watcher = ProfileWatcher { [weak self] source in
            Task { @MainActor in self?.profilesChanged(source) }
        }
        // Pick up profile-pushed preference changes while running.
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil,
                                               queue: .main) { [weak self] _ in
            Task { @MainActor in self?.syncFromDefaults() }
        }
    }

    var isBusy: Bool { phase == .quitting || phase == .relaunching }
    var isSettingsRunning: Bool { !runningSettings().isEmpty }

    static let maxFavourites = 10

    /// Ordered pane IDs for the quick buttons. Admins can set (and lock) FavouritePanes by MDM.
    @Published private(set) var favouriteIDs: [String] = Refresher.storedFavouriteIDs()

    private static func storedFavouriteIDs() -> [String] {
        UserDefaults.standard.stringArray(forKey: Pref.favouritePanes.rawValue) ?? defaultFavouriteIDs
    }

    var favourites: [Pane] { favouriteIDs.compactMap { id in panes.first { $0.id == id } } }
    var nonFavourites: [Pane] { panes.filter { !favouriteIDs.contains($0.id) } }
    var canEditFavourites: Bool { !Pref.favouritePanes.isManaged }

    func addFavourite(_ pane: Pane) {
        guard canEditFavourites, !favouriteIDs.contains(pane.id), favouriteIDs.count < Self.maxFavourites else { return }
        saveFavourites(favouriteIDs + [pane.id])
    }

    func removeFavourite(_ pane: Pane) {
        guard canEditFavourites else { return }
        saveFavourites(favouriteIDs.filter { $0 != pane.id })
    }

    func moveFavourites(from source: IndexSet, to destination: Int) {
        guard canEditFavourites else { return }
        // operate on visible (installed) panes only, so indexes match the list
        var ids = favourites.map(\.id)
        ids.move(fromOffsets: source, toOffset: destination)
        saveFavourites(ids)
    }

    /// Move one favourite before another (drag and drop onto a button).
    func moveFavourite(_ id: String, before target: String) {
        guard canEditFavourites, id != target else { return }
        var ids = favourites.map(\.id)
        guard let from = ids.firstIndex(of: id), let to = ids.firstIndex(of: target) else { return }
        ids.move(fromOffsets: [from], toOffset: to > from ? to + 1 : to)
        saveFavourites(ids)
    }

    func resetFavourites() {
        guard canEditFavourites else { return }
        UserDefaults.standard.removeObject(forKey: Pref.favouritePanes.rawValue)
        favouriteIDs = Self.storedFavouriteIDs()
    }

    private func saveFavourites(_ ids: [String]) {
        favouriteIDs = ids
        Pref.favouritePanes.set(ids)
    }

    private func syncFromDefaults() {
        if reopenSamePane != Pref.reopenSamePane.bool { reopenSamePane = Pref.reopenSamePane.bool }
        if deepRefresh != Pref.deepRefresh.bool { deepRefresh = Pref.deepRefresh.bool }
        if autoRefresh != Pref.autoRefreshOnProfileChange.bool { autoRefresh = Pref.autoRefreshOnProfileChange.bool }
        let favs = Self.storedFavouriteIDs()
        if favs != favouriteIDs { favouriteIDs = favs }
    }

    // MARK: Catalog

    /// Reads every Settings pane extension so a window title can be mapped back to a pane ID.
    private func loadCatalog() {
        var found: [Pane] = []
        for dir in ["/System/Library/ExtensionKit/Extensions", "/Library/ExtensionKit/Extensions"] {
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
        log.info("Loaded \(found.count) Settings panes")
    }

    /// Extensions whose bundle name differs from the title System Settings shows.
    private static let fixups = [
        "com.apple.Battery-Settings.extension": "Battery",
        "com.apple.HeadphoneSettings": "Headphones",
    ]

    private static func normalise(_ s: String) -> String {
        s.replacingOccurrences(of: "\u{2011}", with: "-").lowercased().trimmingCharacters(in: .whitespaces)
    }

    // MARK: Entry points

    func refresh() { run(Request()) }
    func open(_ pane: Pane) { run(Request(pane: pane.id)) }

    func run(_ request: Request) {
        guard !isBusy else { return }
        Task { await perform(request) }
    }

    private func profilesChanged(_ source: String) {
        guard autoRefresh else { return }
        if let last = lastRefresh, Date().timeIntervalSince(last) < 5 { return } // just refreshed
        guard isSettingsRunning else {
            log.info("Profiles changed; System Settings closed, nothing to do")
            return
        }
        lastAutoRefresh = Date()
        run(Request(ifRunning: true, reason: "profile change (\(source))"))
    }

    // MARK: Refresh

    private func perform(_ req: Request) async {
        if req.ifRunning && !isSettingsRunning {
            log.info("Skipped refresh (\(req.reason, privacy: .public)): System Settings not open")
            await show(.skipped("System Settings is closed"))
            return
        }
        let deep = req.deep ?? deepRefresh
        var paneID = req.pane
        var paneName = req.pane.flatMap { id in panes.first { $0.id == id }?.name }

        if paneID == nil, reopenSamePane, let title = currentWindowTitle(),
           let pane = byName[Self.normalise(title)] {
            paneID = pane.id
            paneName = pane.name
        }

        phase = .quitting
        let quit = await quitSettings()
        if deep { killPaneExtensions() }
        guard quit else {
            log.error("System Settings would not quit")
            await show(.failed("System Settings would not quit"))
            return
        }

        phase = .relaunching
        try? await Task.sleep(for: .milliseconds(deep ? 600 : 250))
        let ok = launch(paneID: paneID)
        lastRefresh = Date()
        log.info("Refreshed (\(req.reason, privacy: .public)) deep=\(deep) pane=\(paneID ?? "-", privacy: .public) ok=\(ok)")
        await show(ok ? .done(paneName ?? "System Settings") : .failed("Could not relaunch System Settings"))
    }

    private func show(_ p: Phase) async {
        phase = p
        try? await Task.sleep(for: .seconds(3))
        if phase == p { phase = .idle }
    }

    private func runningSettings() -> [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: Self.settingsBundleID)
    }

    /// Title of the front Settings window, e.g. "Device Management". Never launches Settings.
    /// (On macOS 27 the scripting `current pane` property is broken; the window name works.)
    private func currentWindowTitle() -> String? {
        guard isSettingsRunning else { return nil }
        let src = "tell application id \"\(Self.settingsBundleID)\" to get name of window 1"
        var err: NSDictionary?
        let result = NSAppleScript(source: src)?.executeAndReturnError(&err)
        if let err { log.notice("Window title unavailable: \(err.description, privacy: .public)") }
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
        var killed = 0
        for line in out.split(separator: "\n") {
            let parts = line.trimmingCharacters(in: .whitespaces).split(separator: " ", maxSplits: 1)
            guard parts.count == 2, let pid = pid_t(parts[0]), paths.contains(String(parts[1])) else { continue }
            if kill(pid, SIGTERM) == 0 { killed += 1 }
        }
        log.info("Deep refresh stopped \(killed) pane extension(s)")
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
