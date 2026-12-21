import Foundation
import notify

/// Fires (debounced) when configuration profiles or managed preferences change.
/// Uses the system's own Darwin notifications plus a watch on /Library/Managed Preferences.
final class ProfileWatcher {
    static let notificationNames = [
        "com.apple.ManagedConfiguration.profileListChanged",
        "com.apple.MCX._managementStatusChangedForDomains",
        "com.apple.mcx.ManagedPreferencesChanged",
    ]

    private var tokens: [Int32] = []
    private var dirSource: DispatchSourceFileSystemObject?
    private var pending: DispatchWorkItem?
    private let onChange: (String) -> Void

    init(onChange: @escaping (String) -> Void) {
        self.onChange = onChange
        for name in Self.notificationNames {
            var token: Int32 = 0
            let status = notify_register_dispatch(name, &token, .main) { [weak self] _ in
                self?.trigger(name)
            }
            if status == NOTIFY_STATUS_OK { tokens.append(token) }
        }
        let fd = open("/Library/Managed Preferences", O_EVTONLY)
        if fd >= 0 {
            let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete],
                                                                queue: .main)
            src.setEventHandler { [weak self] in self?.trigger("Managed Preferences folder") }
            src.setCancelHandler { close(fd) }
            src.resume()
            dirSource = src
        }
        log.info("Watching for profile changes (\(self.tokens.count) notifications)")
    }

    /// Profile installs fire several signals in a burst; wait for quiet before acting.
    private func trigger(_ source: String) {
        log.info("Profile change signal: \(source, privacy: .public)")
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.onChange(source) }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: work)
    }

    deinit {
        tokens.forEach { notify_cancel($0) }
        dirSource?.cancel()
    }
}
