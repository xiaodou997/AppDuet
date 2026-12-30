import AppKit
import Darwin
import Foundation

public struct Snapshot: Codable {
    public var slot: Int
    public var iconTint: String?
    public var source: Build?
    public var copy: Build?
    public var sourcePID: Int32?
    public var copyPID: Int32?
    public var usage: Usage?
    public var previous: Build?
    public var issues: [String] = []
    public var path: String
}

public struct Report: Codable {
    public let build: Build
    public let initial: Usage
    public let signed: Usage
    public let installed: Bool
}

public struct Manager {
    public let source = URL(fileURLWithPath: "/Applications/WeChat.app")
    public static let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
        "Applications/双开")
    public let directory: URL
    public let slot: Slot
    private var bundle: WeChatBundle { WeChatBundle(slot: slot) }
    public var copy: URL { directory.appendingPathComponent(slot.fileName) }
    var previous: URL { directory.appendingPathComponent(slot.backupName) }
    private let fm = FileManager.default

    public init(slot: Slot = .second) {
        self.init(slot: slot, directory: Self.root)
    }

    init(slot: Slot, directory: URL) {
        self.slot = slot
        self.directory = directory
    }

    private func running(copy second: Bool) -> NSRunningApplication? {
        let id = second ? bundle.copyID : bundle.originalID
        let path = second ? copy : source
        return NSRunningApplication.runningApplications(withBundleIdentifier: id).first {
            $0.bundleURL?.standardizedFileURL.path == path.path && !$0.isTerminated
        }
    }

    public func processes() -> (Int32?, Int32?) {
        (running(copy: false)?.processIdentifier, running(copy: true)?.processIdentifier)
    }

    public func status(onIssue: ((Int, Error) -> Void)? = nil) -> Snapshot {
        var s = Snapshot(slot: slot.id, path: copy.path)
        (s.sourcePID, s.copyPID) = processes()
        do { s.source = try bundle.check(source, copy: false) } catch {
            onIssue?(1, error)
            s.issues.append("原版 · " + error.localizedDescription)
        }
        if Storage.exists(directory) {
            do { try Storage.realDirectory(directory) } catch {
                onIssue?(slot.id, error)
                s.issues.append(error.localizedDescription)
                return s
            }
        }
        if Storage.exists(copy) {
            do {
                s.copy = try bundle.check(copy, copy: true)
                s.iconTint = try bundle.info(copy)["DualMacTint"] as? String ?? Tint.blue.rawValue
                s.usage = try Usage.measure(copy)
            } catch {
                onIssue?(slot.id, error)
                s.issues.append("副本 · " + error.localizedDescription)
            }
        }
        if Storage.exists(previous) {
            do { s.previous = try bundle.check(previous, copy: true) } catch {
                s.issues.append("备份 · " + error.localizedDescription)
            }
        }
        return s
    }

    private func withLock<T>(_ operation: () throws -> T) throws -> T {
        let parent = directory.deletingLastPathComponent()
        for dir in [parent, directory] {
            if !Storage.exists(dir) {
                try fm.createDirectory(
                    at: dir, withIntermediateDirectories: false,
                    attributes: [.posixPermissions: 0o700])
            }
            try Storage.realDirectory(dir)
        }
        return try Storage.locked(directory, operation: operation)
    }

    private func requireStopped() throws {
        guard
            NSRunningApplication.runningApplications(withBundleIdentifier: bundle.copyID)
                .allSatisfy({ $0.isTerminated })
        else { throw DualError("请先退出\(slot.name)，原版可继续运行。", .running) }
    }

    public func verify() throws {
        _ = try bundle.verified(source, copy: false)
        if Storage.exists(copy) {
            try Storage.realDirectory(directory)
            _ = try bundle.verified(copy, copy: true)
        }
    }

    public enum Mode { case probe, create, rebuild }

    public func prepare(_ mode: Mode, tint: Tint? = nil) throws -> Report {
        try withLock {
            let build = try bundle.verified(source, copy: false)
            guard build.version.hasPrefix("4.2.") else {
                throw DualError("验证版只对微信 4.2.x 开放测试，当前为 \(build.label)。", .unsupported)
            }
            if mode != .probe { try requireStopped() }
            if mode == .create && (Storage.exists(copy) || Storage.exists(previous)) {
                throw DualError("目标已存在。创建不会覆盖现有副本。", .conflict)
            }
            if mode == .rebuild {
                // The existing local signature may use an earlier entitlement set.
                // Do not launch it or copy any of its contents into the replacement.
                _ = try bundle.check(copy, copy: true)
                guard !Storage.exists(previous) else {
                    throw DualError("已保留上一版。再次重建前请先将备份移到废纸篓。", .backup)
                }
            }
            let sourceSize = try Usage.measure(source)
            try Storage.checkVolume(source, directory, required: sourceSize.logical + 512 * 1024 * 1024)
            let work = directory.appendingPathComponent(".staging-" + UUID().uuidString)
            try fm.createDirectory(
                at: work, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            let staged = work.appendingPathComponent(copy.lastPathComponent)
            var retainWork = false
            defer { if !retainWork { try? fm.removeItem(at: work) } }
            try Storage.clone(source, to: staged)
            guard try bundle.verified(staged, copy: false) == build else {
                throw DualError("克隆期间应用版本变化，请重试。", .updated)
            }
            let before = try Usage.measure(staged)
            let currentColor =
                mode == .rebuild
                ? (try bundle.info(copy)["DualMacTint"] as? String).flatMap(Tint.init(rawValue:)) : nil
            try bundle.prepare(staged, in: work, tint: tint ?? currentColor ?? slot.defaultTint)
            guard try bundle.verified(staged, copy: true) == build,
                try bundle.verified(source, copy: false) == build
            else {
                throw DualError("创建期间原版微信已变化，候选副本未安装。", .updated)
            }
            let after = try Usage.measure(staged)
            switch mode {
            case .probe: break
            case .create:
                try requireStopped()
                guard renamex_np(staged.path, copy.path, UInt32(RENAME_EXCL)) == 0 else {
                    throw posix("安装副本")
                }
            case .rebuild:
                try requireStopped()
                _ = try bundle.check(copy, copy: true)
                try Storage.swap(staged, copy)
                do { try fm.moveItem(at: staged, to: previous) } catch {
                    retainWork = true
                    try Storage.swap(staged, copy)
                    retainWork = false
                    throw error
                }
            }
            if mode != .probe && directory == Self.root { Slot.remember([slot]) }
            return Report(build: build, initial: before, signed: after, installed: mode != .probe)
        }
    }

    public func rollback() throws {
        try withLock {
            try requireStopped()
            _ = try bundle.check(copy, copy: true)
            _ = try bundle.verified(previous, copy: true)
            try Storage.swap(copy, previous)
        }
    }

    public func trash(backup: Bool = false) throws {
        try withLock {
            try requireStopped()
            let target = backup ? previous : copy
            _ = try bundle.check(target, copy: true)
            guard backup || !Storage.exists(previous) else {
                throw DualError("请先处理上一版备份，移除副本不会自动删除备份。", .backup)
            }
            if directory == Self.root { Slot.remember([slot]) }
            try fm.trashItem(at: target, resultingItemURL: nil)
        }
    }

    // Calls open by absolute path. Never terminate the original, even on a failed launch.
    public func launch(second: Bool, background: Bool = false) throws {
        let url = second ? copy : source
        func start() throws {
            _ = try bundle.verified(url, copy: second)
            if second && running(copy: true) == nil { try requireStopped() }
            _ = try command("/usr/bin/open", (background ? ["-g"] : []) + [url.path])
        }
        if second { try withLock(start) } else { try start() }
    }

    public func stopCopy() throws {
        try withLock {
            _ = try bundle.check(copy, copy: true)
            guard let app = running(copy: true) else { throw DualError("\(slot.name) 没有运行。", .stopped) }
            guard app.terminate() else { throw DualError("\(slot.name) 未接受退出请求，请在应用内正常退出。") }
        }
    }
}
