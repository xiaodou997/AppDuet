import Darwin
import Foundation

// The log accepts typed events only. Raw CLI arguments, command stderr, user-defined
// aliases, file paths and localized error descriptions must never enter a report.
// Keep 0.2.x wire values stable. Only translate their presentation.
public enum DiagnosticAction: String, Codable, CaseIterable {
    public var label: String { L("action." + String(describing: self)) }
    case profile = "浏览器配置"
    case scan = "检查应用"
    case verify = "校验签名与权限"
    case probe = "试建副本"
    case create = "创建副本"
    case rebuild = "重建副本"
    case rollback = "回退副本"
    case remove = "移除副本"
    case discard = "移除备份"
    case launch = "打开应用"
    case stop = "请求退出"
    case loginItem = "登录项设置"
    case command = "命令行"
    case observe = "观察到副本退出"
    case mismatch = "原版与副本版本不同"
    case mark = "手动记录"
}

public enum Fault: String, Codable, CaseIterable {
    public var label: String { L("fault." + String(describing: self)) }
    case app = "应用操作失败"
    case metadata = "应用信息无效"
    case identity = "应用标识不匹配"
    case verify = "签名校验失败"
    case sign = "本地签名失败"
    case permissions = "签名权限读取失败"
    case sandbox = "缺少沙盒或权限异常"
    case icon = "生成图标失败"
    case filesystem = "文件系统操作失败"
    case volume = "需要同一 APFS 卷"
    case capacity = "磁盘空间不足"
    case conflict = "目标已存在"
    case unsafePath = "路径异常"
    case lock = "操作进行中"
    case running = "副本仍在运行"
    case stopped = "副本未运行"
    case unsupported = "不支持的版本"
    case updated = "创建时原版版本变化"
    case backup = "需先处理上一版备份"
    case launch = "启动请求失败"
    case earlyExit = "启动 15 秒后未检测到进程"
    case arguments = "命令参数无效"
    case cocoa = "系统文件或应用错误"
    case system = "系统调用失败"
    case service = "系统服务错误"
    case other = "其他错误"

    static func classify(_ error: Error) -> (Fault, Int?) {
        if let local = error as? DualError { return (local.fault, local.number) }
        let ns = error as NSError
        switch ns.domain {
        case NSCocoaErrorDomain: return (.cocoa, ns.code)
        case NSPOSIXErrorDomain: return (.system, ns.code)
        case "SMAppServiceErrorDomain", "CFErrorDomainLaunchd", "CFErrorDomainSMJobBless":
            return (.service, ns.code)
        default: return (.other, ns.code)
        }
    }
}

public struct DiagnosticEvent: Codable, Identifiable {
    public enum Channel: String, Codable, CaseIterable { case app, cli }
    public let id: UUID
    public let time: Date
    public let action: DiagnosticAction
    public let channel: Channel
    public let slot: Int?
    public let fault: Fault?
    public let code: Int?
    public let running: Bool?
    public let managerVersion: String?
    public let systemVersion: String
    public let original: String?
    public let copy: String?
    public let secondsSinceWake: Int?
    public let lifetimeSeconds: Int?

    private static func numeric(_ text: String?) -> String? {
        guard let text, !text.isEmpty, text.utf8.count <= 32,
            text.utf8.allSatisfy({ (48...57).contains($0) || $0 == 46 })
        else { return nil }
        return text
    }

    private static func version(_ build: Build?) -> String? {
        guard let version = numeric(build?.version), let number = numeric(build?.number) else { return nil }
        return version + " (" + number + ")"
    }

    public init(
        _ action: DiagnosticAction, channel: Channel = .app, slot: Int? = nil,
        error: Error? = nil, state: Snapshot? = nil, wake: Date? = nil,
        launch: Date? = nil, now: Date = Date()
    ) {
        id = UUID()
        time = now
        self.action = action
        self.channel = channel
        self.slot = slot
        let detail = error.map(Fault.classify)
        fault = detail?.0
        code = detail?.1
        managerVersion = Self.numeric(
            Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        let os = ProcessInfo.processInfo.operatingSystemVersion
        systemVersion = "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
        original = Self.version(state?.source)
        copy = slot == state?.slot ? Self.version(state?.copy) : nil
        if let state, slot == 1 {
            running = state.sourcePID != nil
        } else if let state, slot == state.slot {
            running = state.copyPID != nil
        } else {
            running = nil
        }
        secondsSinceWake = wake.map { max(0, Int(now.timeIntervalSince($0))) }
        lifetimeSeconds = launch.map { max(0, Int(now.timeIntervalSince($0))) }
    }

    public var summary: String {
        var parts = [
            ISO8601DateFormatter().string(from: time), channel == .app ? L("log.app") : L("log.cli"),
        ]
        if let slot { parts.append(slot == 1 ? L("common.original") : L("app.number", slot)) }
        if action != .command || channel != .cli { parts.append(action.label) }
        parts.append(details)
        return parts.joined(separator: " · ")
    }
    private func duration(_ seconds: Int) -> String {
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        if hours > 0 { return L("log.hours", hours, minutes) }
        if minutes > 0 { return L("log.minutes", minutes, seconds % 60) }
        return L("log.seconds", seconds)
    }

    public var details: String {
        var parts: [String] = []
        if let fault { parts.append(fault.label) }
        if let code { parts.append(L("log.code", code)) }
        if let running, lifetimeSeconds == nil || !running {
            parts.append(running ? L("log.running") : L("log.notRunning"))
        }
        if let lifetimeSeconds { parts.append(L("log.uptime", duration(lifetimeSeconds))) }
        if let secondsSinceWake { parts.append(L("log.wake", duration(secondsSinceWake))) }
        parts.append("AppDuet " + (managerVersion ?? L("about.dev")))
        parts.append("macOS \(systemVersion)")
        if let original, original == copy {
            parts.append(L("log.both", original))
        } else {
            if let original { parts.append(L("log.original", original)) }
            if let copy { parts.append(L("log.copy", copy)) }
        }
        return parts.joined(separator: " · ")
    }

    func coalesces(_ other: DiagnosticEvent) -> Bool {
        guard action == .scan || action == .mismatch else { return false }
        return action == other.action && slot == other.slot && fault == other.fault
            && code == other.code && channel == other.channel
            && original == other.original && copy == other.copy
            && time.timeIntervalSince(other.time) >= 0 && time.timeIntervalSince(other.time) < 3600
    }
}

public struct DiagnosticLog {
    public static let local = DiagnosticLog(
        directory:
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DualMac"))
    public let directory: URL
    public var file: URL { directory.appendingPathComponent("diagnostics.json") }
    static let limit = 200
    static let retention: TimeInterval = 30 * 86400

    private func update(now: Date, _ change: (inout [DiagnosticEvent]) -> Void) throws -> [DiagnosticEvent] {
        let fm = FileManager.default
        try fm.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        return try Storage.locked(directory, wait: true) {
            var info = stat()
            var records: [DiagnosticEvent] = []
            if lstat(file.path, &info) == 0 {
                guard info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1, info.st_size <= 1024 * 1024 else {
                    throw DualError(L("errors.logs"), .unsafePath)
                }
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                records = try decoder.decode([DiagnosticEvent].self, from: Data(contentsOf: file))
            } else if errno != ENOENT {
                throw posix(L("errors.readLogs"))
            }
            let before = records.map(\.id)
            records.removeAll { now.timeIntervalSince($0.time) > Self.retention }
            change(&records)
            if records.count > Self.limit { records.removeFirst(records.count - Self.limit) }
            if before != records.map(\.id) {
                let encoder = JSONEncoder()
                encoder.dateEncodingStrategy = .iso8601
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                try encoder.encode(records).write(to: file, options: .atomic)
                try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            }
            return records
        }
    }

    public func append(_ event: DiagnosticEvent) throws {
        _ = try update(now: event.time) { entries in
            if !entries.contains(where: { event.coalesces($0) }) { entries.append(event) }
        }
    }
    public func read(now: Date = Date()) throws -> [DiagnosticEvent] {
        try update(now: now) { _ in }.reversed()
    }
    public func clear() throws {
        _ = try update(now: Date()) { $0.removeAll() }
    }
}
