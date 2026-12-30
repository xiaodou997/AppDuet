import AppKit

/// Keep handles only for new processes returned to this manager. A bundle ID
/// alone cannot identify the intended Chrome window, especially after a restart.
@MainActor
public final class BrowserLauncher {
    private let store: BrowserProfiles
    private var opened: [UUID: NSRunningApplication] = [:]

    public init(store: BrowserProfiles = BrowserProfiles()) { self.store = store }

    @discardableResult
    public func open(_ id: UUID, activate: Bool = true) async throws -> NSRunningApplication {
        if let app = opened[id], !app.isTerminated,
            app.bundleURL?.standardizedFileURL.path == BrowserProfiles.chrome.path
        {
            _ = try store.activeDirectory(id)
            if !activate || app.activate(options: [.activateIgnoringOtherApps]) { return app }
        }

        let store = self.store
        let arguments = try await Task.detached(priority: .userInitiated) {
            try store.launchArguments(for: id)
        }.value
        let existing = Set(
            NSRunningApplication.runningApplications(withBundleIdentifier: AppAdapter.chrome.id).map(
                \.processIdentifier))
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        config.activates = activate
        config.arguments = arguments
        let app = try await NSWorkspace.shared.openApplication(
            at: BrowserProfiles.chrome, configuration: config)
        if !existing.contains(app.processIdentifier), app.bundleIdentifier == AppAdapter.chrome.id,
            app.bundleURL?.standardizedFileURL.path == BrowserProfiles.chrome.path
        {
            opened[id] = app
        }
        return app
    }
}
