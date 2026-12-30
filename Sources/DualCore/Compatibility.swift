import Foundation

/// Metadata selects guidance only. Each implementation independently verifies its source.
public enum AppRoute: String, CaseIterable, Codable {
    case copy, builtIn, profile, web, unknown

    public var title: String { L("route." + rawValue) }
    public var detail: String { self == .unknown ? L("inspect.unknown") : L("route." + rawValue + ".detail") }
}

public enum Capability: String, Codable, CaseIterable {
    case inspect, createCopy, launchCopy, quitCopy, rebuild, rollback, removeCopy
    case createProfile, launchProfile, renameProfile, archiveProfile, restoreProfile
}

/// A compiled-in catalog, not a plugin loader. The catalog never executes paths or
/// command strings from an inspected bundle, the network or a user editable manifest.
public struct AppAdapter: Codable {
    public let id: String
    public let route: AppRoute
    public let capabilities: [Capability]
    let reasonKey: String

    public static let wechat = AppAdapter(
        id: WeChatBundle(slot: .second).originalID, route: .copy,
        capabilities: [.inspect, .createCopy, .launchCopy, .quitCopy, .rebuild, .rollback, .removeCopy],
        reasonKey: "inspect.eligible")
    public static let chrome = AppAdapter(
        id: "com.google.Chrome", route: .profile,
        capabilities: [
            .inspect, .createProfile, .launchProfile, .renameProfile, .archiveProfile, .restoreProfile,
        ],
        reasonKey: "inspect.chrome")
    public static let catalog: [AppAdapter] = [
        .wechat, .chrome,
        AppAdapter(
            id: "ru.keepcoder.Telegram", route: .builtIn, capabilities: [.inspect],
            reasonKey: "inspect.native"),
        AppAdapter(
            id: "org.mozilla.firefox", route: .profile, capabilities: [.inspect],
            reasonKey: "inspect.profiles"),
    ]

    static func match(id: String) -> AppAdapter? {
        catalog.first { $0.id == id }
    }
}

public struct Assessment {
    public let name: String
    public let route: AppRoute
    public let reasonKey: String
    public let capabilities: [Capability]

    public static func inspect(_ url: URL) throws -> Assessment {
        guard url.isFileURL, url.pathExtension.lowercased() == "app" else {
            throw DualError(L("inspect.invalid"), .metadata)
        }
        try Storage.realDirectory(url)
        let contents = url.appendingPathComponent("Contents")
        try Storage.realDirectory(contents)
        let info = contents.appendingPathComponent("Info.plist")
        let attrs = try info.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard attrs.isRegularFile == true, attrs.isSymbolicLink == false, let size = attrs.fileSize,
            size < 4 * 1024 * 1024
        else { throw DualError(L("inspect.invalid"), .metadata) }
        let p = try plist(Data(contentsOf: info))
        guard let id = p["CFBundleIdentifier"] as? String, !id.isEmpty,
            p["CFBundlePackageType"] as? String == "APPL"
        else { throw DualError(L("inspect.invalid"), .metadata) }
        return classify(
            name: url.deletingPathExtension().lastPathComponent, id: id,
            version: p["CFBundleShortVersionString"] as? String,
            atSource: url.standardizedFileURL.path
                == (id == AppAdapter.chrome.id ? BrowserProfiles.chrome : Manager().source).path)
    }

    static func classify(name: String, id: String, version: String?, atSource: Bool) -> Assessment {
        func advice(_ route: AppRoute, _ key: String) -> Assessment {
            Assessment(name: name, route: route, reasonKey: "inspect." + key, capabilities: [.inspect])
        }
        guard let adapter = AppAdapter.match(id: id) else { return advice(.unknown, "unknown") }
        if adapter.id == AppAdapter.wechat.id {
            guard atSource else { return advice(.unknown, "path") }
            guard let version, Manager.supports(version) else { return advice(.unknown, "version") }
        }
        if adapter.id == AppAdapter.chrome.id && !atSource { return advice(.profile, "chromePath") }
        return Assessment(
            name: name, route: adapter.route, reasonKey: adapter.reasonKey, capabilities: adapter.capabilities
        )
    }
}
