import SwiftUI
import Combine
import Carbon.HIToolbox
import ServiceManagement

@main
struct SettingsRefreshApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @AppStorage(Pref.showMenuBarIcon.rawValue) private var showIcon = true

    var body: some Scene {
        // ShowMenuBarIcon=false (e.g. via MDM) runs headless: hotkey, CLI and auto-refresh only.
        MenuBarExtra(isInserted: Binding(get: { showIcon }, set: { if !Pref.showMenuBarIcon.isManaged { showIcon = $0 } })) {
            PopoverView()
                .environmentObject(delegate.refresher)
        } label: {
            MenuBarIcon().environmentObject(delegate.refresher)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let refresher = Refresher()
    private var hotKey: HotKey?

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(handleURL(_:reply:)),
            forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // --snapshot <png>: render the popover for docs/screenshots, then exit.
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            NSApp.appearance = NSAppearance(named: args.contains("--dark") ? .darkAqua : .aqua)
            let host = NSHostingView(rootView: PopoverView().environmentObject(refresher)
                .background(.regularMaterial))
            host.frame.size = host.fittingSize
            let win = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            win.contentView = host
            win.isOpaque = false
            win.backgroundColor = .clear
            win.orderFrontRegardless()
            RunLoop.main.run(until: Date().addingTimeInterval(1.0))
            if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: args[i + 1]))
            }
            let shot = Process()
            shot.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            shot.arguments = ["-x", "-o", "-l\(win.windowNumber)", args[i + 1].replacingOccurrences(of: ".png", with: "-screen.png")]
            try? shot.run(); shot.waitUntilExit()
            exit(0)
        }
        updateHotKey()
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil,
                                               queue: .main) { [weak self] _ in
            Task { @MainActor in self?.updateHotKey() }
        }
        log.info("Started, version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?", privacy: .public)")
    }

    /// ⌃⌥⌘R anywhere, unless HotKeyEnabled is off.
    private func updateHotKey() {
        let want = Pref.hotKeyEnabled.bool
        if want, hotKey == nil {
            hotKey = HotKey(keyCode: UInt32(kVK_ANSI_R),
                            modifiers: UInt32(cmdKey | optionKey | controlKey)) { [weak self] in
                self?.refresher.run(.init(reason: "hotkey"))
            }
        } else if !want {
            hotKey = nil
        }
    }

    /// Opening the app again (Finder, Spotlight, Dock) runs a refresh.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        refresher.run(.init(reason: "app reopened"))
        return false
    }

    /// settingsrefresh://refresh[?ifRunning=1&deep=1]
    /// settingsrefresh://open/<pane id>[?deep=1]
    @objc private func handleURL(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let str = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let url = URL(string: str), url.scheme == "settingsrefresh" else { return }
        let query = Dictionary((URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? [])
            .map { ($0.name.lowercased(), $0.value ?? "1") }, uniquingKeysWith: { a, _ in a })
        func flag(_ k: String) -> Bool? { query[k].map { ["1", "true", "yes"].contains($0.lowercased()) } }

        var req = Refresher.Request(reason: "url")
        req.deep = flag("deep")
        req.ifRunning = flag("ifrunning") ?? false
        if url.host == "open", let id = url.pathComponents.dropFirst().first {
            req.pane = id
            req.ifRunning = false
        }
        refresher.run(req)
    }
}

struct MenuBarIcon: View {
    @EnvironmentObject var refresher: Refresher
    var body: some View {
        Image(systemName: refresher.isBusy ? "arrow.triangle.2.circlepath" : "gearshape.arrow.triangle.2.circlepath")
    }
}

// MARK: - Popover

struct PopoverView: View {
    @EnvironmentObject var refresher: Refresher
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var spin = 0.0
    @State private var tick = Date()
    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    /// Installed by the pkg: starts the app at login for every user.
    private static let systemAgentInstalled = FileManager.default.fileExists(
        atPath: "/Library/LaunchAgents/com.kavanjoshi.SettingsRefresh.plist")

    private var anyManaged: Bool { Pref.allCases.contains { $0.isManaged } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            refreshButton
            options
            Divider()
            shortcuts
            Divider()
            footer
        }
        .padding(16)
        .frame(width: 360)
        .onReceive(timer) { tick = $0 }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 1) {
                Text("Settings Refresh").font(.headline)
                HStack(spacing: 5) {
                    Circle().fill(running ? Color.green : Color.secondary.opacity(0.5))
                        .frame(width: 6, height: 6)
                    Text(running ? "System Settings is open" : "System Settings is closed")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
    }

    private var running: Bool { _ = tick; return refresher.isSettingsRunning }

    // MARK: Main button

    private var refreshButton: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.easeInOut(duration: 0.9)) { spin += 360 }
                refresher.run(.init(reason: "button"))
            } label: {
                HStack {
                    Image(systemName: "arrow.clockwise")
                        .rotationEffect(.degrees(spin))
                    Text(refresher.isBusy ? "Refreshing…" : "Refresh System Settings")
                        .fontWeight(.semibold)
                    Spacer()
                    if Pref.hotKeyEnabled.bool {
                        Text("⌃⌥⌘R").font(.caption.monospaced()).opacity(0.75)
                    }
                }
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity)
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
            .disabled(refresher.isBusy)
            .keyboardShortcut(.defaultAction)

            statusLine
                .font(.caption)
                .frame(height: 14)
                .animation(.easeInOut(duration: 0.2), value: refresher.phase)
        }
    }

    @ViewBuilder private var statusLine: some View {
        switch refresher.phase {
        case .idle:
            Text(lastText).foregroundStyle(.secondary)
        case .quitting:
            Label("Quitting System Settings…", systemImage: "xmark.circle").foregroundStyle(.secondary)
        case .relaunching:
            Label("Relaunching…", systemImage: "arrow.up.forward.app").foregroundStyle(.secondary)
        case .done(let name):
            Label("Reopened on \(name)", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .skipped(let why):
            Label(why, systemImage: "minus.circle").foregroundStyle(.secondary)
        case .failed(let why):
            Label(why, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
    }

    private var lastText: String {
        _ = tick
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .full
        if let auto = refresher.lastAutoRefresh, auto == refresher.lastRefresh {
            return "Auto-refreshed after a profile change \(f.localizedString(for: auto, relativeTo: Date()))"
        }
        guard let last = refresher.lastRefresh else { return "Quits and reopens System Settings so it shows fresh state." }
        return "Last refreshed \(f.localizedString(for: last, relativeTo: Date()))"
    }

    // MARK: Options

    private var options: some View {
        VStack(alignment: .leading, spacing: 8) {
            optionRow("Reopen on the same pane", "Returns to the page you were on",
                      $refresher.reopenSamePane, managed: Pref.reopenSamePane.isManaged)
            optionRow("Refresh when profiles change", "Only when System Settings is already open",
                      $refresher.autoRefresh, managed: Pref.autoRefreshOnProfileChange.isManaged)
            optionRow("Deep refresh", "Also restarts the pane extensions behind each page",
                      $refresher.deepRefresh, managed: Pref.deepRefresh.isManaged)
            if Self.systemAgentInstalled {
                optionRow("Launch at login", "Set up by the installer for all users", .constant(true), managed: true)
            } else {
                optionRow("Launch at login", nil, $launchAtLogin, managed: false)
                    .onChange(of: launchAtLogin) { _, on in
                        do { on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
                        catch { launchAtLogin = SMAppService.mainApp.status == .enabled }
                    }
            }
        }
    }

    private func optionRow(_ title: String, _ detail: String?, _ value: Binding<Bool>, managed: Bool) -> some View {
        HStack(alignment: .center, spacing: 12) {
            optionLabel(title, detail, managed: managed)
            Spacer(minLength: 0)
            Toggle(title, isOn: value)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .disabled(managed)
        }
    }

    private func optionLabel(_ title: String, _ detail: String?, managed: Bool) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Text(title).font(.callout)
                if managed {
                    Image(systemName: "lock.fill").font(.caption2).foregroundStyle(.secondary)
                        .help("Managed by your organisation")
                }
            }
            if let detail { Text(detail).font(.caption2).foregroundStyle(.secondary) }
        }
    }

    // MARK: Shortcuts

    private var shortcuts: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Open fresh").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                ForEach(refresher.favourites) { pane in
                    PaneButton(pane: pane, symbol: Self.symbols[pane.id] ?? "gearshape") { refresher.open(pane) }
                        .disabled(refresher.isBusy)
                }
            }
            Menu {
                ForEach(refresher.panes) { pane in
                    Button(pane.name) { refresher.open(pane) }
                }
            } label: {
                Label("All panes", systemImage: "list.bullet")
            }
            .menuStyle(.borderlessButton)
            .font(.callout)
            .fixedSize()
        }
    }

    private static let symbols = [
        "com.apple.Profiles-Settings.extension": "checkmark.shield",
        "com.apple.settings.PrivacySecurity.extension": "hand.raised",
        "com.apple.Software-Update-Settings.extension": "arrow.down.circle",
        "com.apple.LoginItems-Settings.extension": "person.badge.key",
        "com.apple.Network-Settings.extension": "network",
        "com.apple.Users-Groups-Settings.extension": "person.2",
        "com.apple.systempreferences.GeneralSettings": "gear",
        "com.apple.SystemProfiler.AboutExtension": "info.circle",
        "com.apple.Sharing-Settings.extension": "square.and.arrow.up",
        "com.apple.wifi-settings-extension": "wifi",
        "com.apple.Desktop-Settings.extension": "dock.rectangle",
        "com.apple.Touch-ID-Settings.extension": "touchid",
    ]

    // MARK: Footer

    private var footer: some View {
        HStack {
            if anyManaged {
                Label("Managed by your organisation", systemImage: "building.2")
                    .font(.caption2).foregroundStyle(.secondary)
            } else {
                Text("Tip: open the app again to refresh")
                    .font(.caption2).foregroundStyle(.tertiary)
            }
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }
                .buttonStyle(.borderless)
                .font(.callout)
                .keyboardShortcut("q")
        }
    }
}

struct PaneButton: View {
    let pane: Refresher.Pane
    let symbol: String
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: symbol)
                    .frame(width: 16)
                    .foregroundStyle(Color.accentColor)
                Text(pane.name).lineLimit(1).minimumScaleFactor(0.8).truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .font(.callout)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.primary.opacity(hover ? 0.1 : 0.05)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help("Quit System Settings and reopen on \(pane.name)")
    }
}
