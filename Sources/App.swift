import SwiftUI
import Combine
import Carbon.HIToolbox
import ServiceManagement

@main
struct SettingsRefreshApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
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

    func applicationDidFinishLaunching(_ notification: Notification) {
        // ⌃⌥⌘R anywhere
        hotKey = HotKey(keyCode: UInt32(kVK_ANSI_R),
                        modifiers: UInt32(cmdKey | optionKey | controlKey)) { [weak self] in
            self?.refresher.refresh()
        }
    }

    /// Opening the app again (Finder, Spotlight, Dock) runs a refresh.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        refresher.refresh()
        return false
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(handleURL(_:reply:)),
            forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    /// settingsrefresh://refresh  ·  settingsrefresh://open/com.apple.Profiles-Settings.extension
    @objc private func handleURL(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let str = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let url = URL(string: str), url.scheme == "settingsrefresh" else { return }
        if url.host == "open", let id = url.pathComponents.dropFirst().first,
           let pane = refresher.panes.first(where: { $0.id == id }) {
            refresher.open(pane)
        } else {
            refresher.refresh()
        }
    }
}

struct MenuBarIcon: View {
    @EnvironmentObject var refresher: Refresher
    var body: some View {
        Image(systemName: refresher.isBusy ? "arrow.triangle.2.circlepath" : "gearshape.arrow.triangle.2.circlepath")
    }
}

struct PopoverView: View {
    @EnvironmentObject var refresher: Refresher
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var spin = 0.0
    @State private var tick = Date()
    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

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
        .frame(width: 320)
        .onReceive(timer) { tick = $0 }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 0.35, green: 0.38, blue: 0.45),
                                                  Color(red: 0.18, green: 0.2, blue: 0.25)],
                                         startPoint: .top, endPoint: .bottom))
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.white)
                    .rotationEffect(.degrees(spin))
            }
            .frame(width: 34, height: 34)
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
                refresher.refresh()
            } label: {
                HStack {
                    Image(systemName: "arrow.clockwise")
                        .rotationEffect(.degrees(spin))
                    Text(refresher.isBusy ? "Refreshing…" : "Refresh System Settings")
                        .fontWeight(.semibold)
                    Spacer()
                    Text("⌃⌥⌘R").font(.caption.monospaced()).opacity(0.75)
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
        case .failed(let why):
            Label(why, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
    }

    private var lastText: String {
        _ = tick
        guard let last = refresher.lastRefresh else { return "Quits and reopens System Settings so it shows fresh state." }
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .full
        return "Last refreshed \(f.localizedString(for: last, relativeTo: Date()))"
    }

    // MARK: Options

    private var options: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $refresher.reopenSamePane) {
                optionLabel("Reopen on the same pane", "Comes back where you were, e.g. Device Management")
            }
            Toggle(isOn: $refresher.hardRefresh) {
                optionLabel("Deep refresh", "Also restarts the pane extensions behind each page")
            }
            Toggle(isOn: $launchAtLogin) {
                optionLabel("Launch at login", nil)
            }
            .onChange(of: launchAtLogin) { _, on in
                do { on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
                catch { launchAtLogin = SMAppService.mainApp.status == .enabled }
            }
        }
        .toggleStyle(.switch)
        .controlSize(.mini)
    }

    private func optionLabel(_ title: String, _ detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.callout)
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
    ]

    // MARK: Footer

    private var footer: some View {
        HStack {
            Text("Tip: open the app again to refresh")
                .font(.caption2).foregroundStyle(.tertiary)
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
                Text(pane.name).lineLimit(1).truncationMode(.tail)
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
