import Foundation

/// Guidance only. An Info.plist is not proof of authenticity. Manager still verifies
/// the original app at its fixed path before it performs any write.
public enum AppRoute: String, CaseIterable {
    case copy, builtIn, profile, web, unknown

    public var title: String { L("route." + rawValue) }
    public var detail: String { self == .unknown ? L("inspect.unknown") : L("route." + rawValue + ".detail") }
}

public struct Assessment {
    public let name: String
    public let route: AppRoute
    public let reasonKey: String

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
            atSource: url.standardizedFileURL.path == Manager().source.path)
    }

    static func classify(name: String, id: String, version: String?, atSource: Bool) -> Assessment {
        func result(_ route: AppRoute, _ key: String) -> Assessment {
            Assessment(name: name, route: route, reasonKey: "inspect." + key)
        }
        switch id {
        case WeChatBundle(slot: .second).originalID:
            guard atSource else { return result(.unknown, "path") }
            guard let version, Manager.supports(version) else { return result(.unknown, "version") }
            return result(.copy, "eligible")
        case "ru.keepcoder.Telegram": return result(.builtIn, "native")
        case "com.google.Chrome", "org.mozilla.firefox": return result(.profile, "profiles")
        default: return result(.unknown, "unknown")
        }
    }
}
