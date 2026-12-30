import Foundation

typealias Plist = [String: Any]

func plist(_ data: Data) throws -> Plist {
    guard let dict = try PropertyListSerialization.propertyList(from: data, format: nil) as? Plist else {
        throw DualError(L("errors.metadata"), .metadata)
    }
    return dict
}

func save(_ obj: Plist, to file: URL) throws {
    let data = try PropertyListSerialization.data(fromPropertyList: obj, format: .xml, options: 0)
    try data.write(to: file, options: .atomic)
}

func command(_ path: String, _ arguments: [String]) throws -> Data {
    let task = Process()
    let stdout = Pipe()
    task.executableURL = URL(fileURLWithPath: path)
    task.arguments = arguments
    task.standardOutput = stdout
    // Capture errors separately to keep codesign's XML stdout intact.
    let errors = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try Data().write(to: errors, options: .withoutOverwriting)
    defer { try? FileManager.default.removeItem(at: errors) }
    let handle = try FileHandle(forWritingTo: errors)
    defer { try? handle.close() }
    task.standardError = handle
    try task.run()
    let output = stdout.fileHandleForReading.readDataToEndOfFile()
    task.waitUntilExit()
    if task.terminationStatus != 0 {
        let detail = (try? String(contentsOf: errors, encoding: .utf8)) ?? ""
        let fault: Fault
        switch path {
        case "/usr/bin/codesign":
            if arguments.contains("--verify") {
                fault = .verify
            } else if arguments.contains("--display") {
                fault = .permissions
            } else {
                fault = .sign
            }
        case "/usr/bin/iconutil": fault = .icon
        case "/usr/bin/open": fault = .launch
        default: fault = .system
        }
        throw DualError(
            L(
                "errors.tool", task.executableURL!.lastPathComponent, task.terminationStatus,
                detail.prefix(640)),
            fault, number: Int(task.terminationStatus))
    }
    return output
}

public struct Build: Codable, Equatable {
    public let version: String
    public let number: String
    public var label: String { "\(version) (\(number))" }

    init(_ info: Plist) throws {
        guard let version = info["CFBundleShortVersionString"] as? String,
            let number = info["CFBundleVersion"] as? String, !number.isEmpty, !version.isEmpty
        else { throw DualError(L("errors.version"), .metadata) }
        self.version = version
        self.number = number
    }
}

struct WeChatBundle {
    let slot: Slot
    var copyID: String { slot.copyID }
    var name: String { slot.diskName }
    let originalID = "com.tencent.xinWeChat"
    let marker = "DualMacManagedSlot"
    let codesign = "/usr/bin/codesign"
    let requirement =
        #"anchor apple generic and identifier "com.tencent.xinWeChat" and entitlement["com.apple.developer.team-identifier"] = "5A4RE8SF68""#

    func info(_ url: URL) throws -> Plist {
        try plist(Data(contentsOf: url.appendingPathComponent("Contents/Info.plist")))
    }

    func check(_ url: URL, copy: Bool) throws -> Build {
        try Storage.realDirectory(url)
        let p = try info(url)
        guard p["CFBundleIdentifier"] as? String == (copy ? copyID : originalID),
            p["CFBundleExecutable"] as? String == "WeChat",
            !copy || p[marker] as? String == slot.markerValue
        else {
            throw DualError(L("errors.identity"), .identity)
        }
        return try Build(p)
    }

    func verified(_ url: URL, copy: Bool) throws -> Build {
        let build = try check(url, copy: copy)
        var arguments = ["--verify", "--deep", "--strict", "--all-architectures"]
        arguments += ["-R=" + (copy ? "identifier \"\(copyID)\"" : requirement)]
        _ = try command(codesign, arguments + [url.path])
        let entitlements = try readEntitlements(url)
        guard entitlements["com.apple.security.app-sandbox"] as? Bool == true else {
            throw DualError(L("errors.sandbox"), .sandbox)
        }
        if copy {
            guard NSDictionary(dictionary: entitlements).isEqual(to: filtered(entitlements)),
                try info(url)["CFBundleURLTypes"] == nil,
                !Storage.exists(url.appendingPathComponent("Contents/PlugIns"))
            else { throw DualError(L("errors.entitlements"), .sandbox) }
        }
        return build
    }

    func readEntitlements(_ url: URL) throws -> Plist {
        try plist(command(codesign, ["--display", "--entitlements", "-", "--xml", url.path]))
    }

    // Only ordinary sandbox capabilities already present in the source. The local
    // signature must not claim Tencent's team, app groups, or keychain groups.
    func filtered(_ source: Plist) -> Plist {
        let keys = [
            "app-sandbox", "cs.allow-jit", "device.audio-input", "device.camera",
            "files.bookmarks.app-scope", "files.downloads.read-write",
            "files.user-selected.read-write", "network.client", "network.server",
            "personal-information.location", "personal-information.photos-library", "print",
        ]
        var result: Plist = [:]
        for key in keys.map({ "com.apple.security." + $0 }) where source[key] as? Bool == true {
            result[key] = true
        }
        // AppEx names its local IPC service after the new bundle. Only share that
        // fresh namespace with the copy's inherited helper processes.
        result["com.apple.security.application-groups"] = [copyID]
        return result
    }

    func rewrite(_ source: Plist) -> Plist {
        var p = source
        p["CFBundleIdentifier"] = copyID
        p["CFBundleName"] = name
        p["CFBundleDisplayName"] = name
        p[marker] = slot.markerValue
        for key in ["CFBundleURLTypes", "CFBundleDocumentTypes", "NSUserActivityTypes", "TeamIdentifier"] {
            p.removeValue(forKey: key)
        }
        return p
    }

    func prepare(_ staged: URL, in work: URL, tint: Tint) throws {
        let fm = FileManager.default
        let contents = staged.appendingPathComponent("Contents")
        let resources = contents.appendingPathComponent("Resources")
        try Storage.realDirectory(contents)
        try Storage.realDirectory(resources)
        try Storage.realDirectory(contents.appendingPathComponent("MacOS"))
        let entitlements = filtered(try readEntitlements(staged))
        let entFile = work.appendingPathComponent("Sandbox.plist")
        try save(entitlements, to: entFile)
        var p = rewrite(try info(staged))
        // Never let the copy register a second set of the original share/file providers.
        let plugins = contents.appendingPathComponent("PlugIns")
        if Storage.exists(plugins) { try fm.removeItem(at: plugins) }
        p["DualMacTint"] = tint.rawValue
        let icon = try Badge.make(in: work, slot: slot, tint: tint)
        try Data(contentsOf: icon).write(
            to: resources.appendingPathComponent("DualMacBadge.icns"), options: .atomic)
        p["CFBundleIconFile"] = "DualMacBadge.icns"
        p.removeValue(forKey: "CFBundleIconName")
        try save(p, to: contents.appendingPathComponent("Info.plist"))
        for locale in try fm.contentsOfDirectory(at: resources, includingPropertiesForKeys: nil)
        where locale.pathExtension == "lproj" {
            try Storage.realDirectory(locale)
            let file = locale.appendingPathComponent("InfoPlist.strings")
            guard Storage.exists(file) else { continue }
            var strings = try plist(Data(contentsOf: file))
            let localized = locale.lastPathComponent == "en.lproj" ? "WeChat \(slot.id)" : name
            strings["CFBundleName"] = localized
            strings["CFBundleDisplayName"] = localized
            try save(strings, to: file)
        }
        // Keep nested binaries and their original signatures intact.
        _ = try command(codesign, ["--force", "--sign", "-", "--entitlements", entFile.path, staged.path])
    }
}
