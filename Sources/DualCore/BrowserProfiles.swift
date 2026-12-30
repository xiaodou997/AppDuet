import Foundation

public struct BrowserProfile: Identifiable, Equatable, Codable {
    public let id: UUID
    public fileprivate(set) var label: String
    public fileprivate(set) var archived: Bool
}

/// One new, AppDuet-owned Chrome user data directory per UUID. Existing browser
/// profiles are never enumerated. Only a label, UUID and archive flag are persisted.
public struct BrowserProfiles {
    public static let chrome = URL(fileURLWithPath: "/Applications/Google Chrome.app")
    private let root: URL
    private let verify: () throws -> Void
    private var index: URL { root.appendingPathComponent("index.json") }
    private let fm = FileManager.default

    public init() {
        root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            "Library/Application Support/AppDuet/Chrome")
        verify = Self.verifyChrome
    }

    init(root: URL, verify: @escaping () throws -> Void) {
        self.root = root
        self.verify = verify
    }

    static func verifyChrome() throws {
        let url = Self.chrome
        guard Storage.exists(url) else { throw DualError(L("browser.missing"), .metadata) }
        try Storage.realDirectory(url)
        let assessment = try Assessment.inspect(url)
        guard assessment.capabilities.contains(.launchProfile) else {
            throw DualError(L("errors.identity"), .identity)
        }
        let requirement =
            #"anchor apple generic and identifier "com.google.Chrome" and certificate leaf[subject.OU] = "EQHXZ8M8AV""#
        _ = try command(
            "/usr/bin/codesign", ["--verify", "--deep", "--all-architectures", "-R=" + requirement, url.path])
        // Managed policy can supersede --user-data-dir. Never try to override it.
        if CFPreferencesAppValueIsForced("UserDataDir" as CFString, AppAdapter.chrome.id as CFString) {
            throw DualError(L("browser.policy"), .unsupported)
        }
    }

    private func directory(_ id: UUID) -> URL {
        root.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    private func cleaned(_ label: String) throws -> String {
        let value = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.count <= 32, value.rangeOfCharacter(from: .controlCharacters) == nil
        else {
            throw DualError(L("browser.invalid"), .arguments)
        }
        return value
    }

    private func read() throws -> [BrowserProfile] {
        guard Storage.exists(index) else { return [] }
        let info = try index.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard info.isRegularFile == true, info.isSymbolicLink == false, (info.fileSize ?? Int.max) < 1_048_576
        else {
            throw DualError(L("browser.index"), .unsafePath)
        }
        let items = try JSONDecoder().decode([BrowserProfile].self, from: Data(contentsOf: index))
        guard Set(items.map(\.id)).count == items.count else {
            throw DualError(L("browser.index"), .metadata)
        }
        for item in items { _ = try cleaned(item.label) }
        return items
    }

    private func modify<T>(_ block: (inout [BrowserProfile]) throws -> T) throws -> T {
        for folder in [root.deletingLastPathComponent(), root] {
            if !Storage.exists(folder) {
                try Storage.realDirectory(folder.deletingLastPathComponent())
                try fm.createDirectory(
                    at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            }
            try Storage.realDirectory(folder)
        }
        return try Storage.locked(root) {
            var items = try read()
            let result = try block(&items)
            guard Set(items.map { $0.label.lowercased() }).count == items.count else {
                throw DualError(L("browser.duplicate"), .conflict)
            }
            let bytes = try JSONEncoder().encode(items)
            guard bytes.count < 1_048_576 else { throw DualError(L("browser.index"), .metadata) }
            try bytes.write(to: index, options: .atomic)
            return result
        }
    }

    public func list() throws -> [BrowserProfile] {
        guard Storage.exists(root) else { return [] }
        try Storage.realDirectory(root)
        return try read()
    }

    public func create(label: String) throws -> BrowserProfile {
        let title = try cleaned(label)
        try verify()
        let item = BrowserProfile(id: UUID(), label: title, archived: false)
        let path = directory(item.id)
        var created = false
        do {
            return try modify { items in
                try fm.createDirectory(
                    at: path, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
                created = true
                items.append(item)
                return item
            }
        } catch {
            // rmdir only succeeds for the empty directory created by this attempt.
            if created { _ = rmdir(path.path) }
            throw error
        }
    }

    public func update(_ id: UUID, label: String? = nil, archived: Bool? = nil) throws {
        try modify { items in
            guard let i = items.firstIndex(where: { $0.id == id }) else {
                throw DualError(L("browser.index"), .metadata)
            }
            if let label { items[i].label = try cleaned(label) }
            if let archived { items[i].archived = archived }
        }
    }

    public func dataDirectory(_ id: UUID) throws -> URL {
        guard try list().contains(where: { $0.id == id }) else {
            throw DualError(L("browser.index"), .metadata)
        }
        let path = directory(id)
        guard Storage.exists(path) else { throw DualError(L("browser.lost"), .filesystem) }
        try Storage.realDirectory(path)
        return path
    }

    func activeDirectory(_ id: UUID) throws -> URL {
        guard let current = try list().first(where: { $0.id == id }), !current.archived else {
            throw DualError(L("browser.inactive"), .metadata)
        }
        return try dataDirectory(id)
    }

    public func launchArguments(for id: UUID) throws -> [String] {
        try verify()
        let path = try activeDirectory(id)
        return ["--user-data-dir=" + path.path, "--no-first-run", "--no-default-browser-check"]
    }
}
