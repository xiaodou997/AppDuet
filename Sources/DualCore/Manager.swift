import AppKit
import Darwin
import Foundation

public struct Snapshot: Codable {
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
    public let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
        "Applications/双开")
    public var copy: URL { directory.appendingPathComponent(WeChatBundle.name + ".app") }
    var previous: URL { directory.appendingPathComponent(".上一版.backup") }
    private let fm = FileManager.default

    public init() {}

    private func running(copy second: Bool) -> NSRunningApplication? {
        let id = second ? WeChatBundle.copyID : WeChatBundle.originalID
        let path = second ? copy : source
        return NSRunningApplication.runningApplications(withBundleIdentifier: id).first {
            $0.bundleURL?.standardizedFileURL.path == path.path && !$0.isTerminated
        }
    }

    public func processes() -> (Int32?, Int32?) {
        (running(copy: false)?.processIdentifier, running(copy: true)?.processIdentifier)
    }

    public func status() -> Snapshot {
        var s = Snapshot(path: copy.path)
        (s.sourcePID, s.copyPID) = processes()
        do { s.source = try WeChatBundle.check(source, copy: false) } catch {
            s.issues.append("原版 · " + error.localizedDescription)
        }
        if Storage.exists(directory) {
            do { try Storage.realDirectory(directory) } catch {
                s.issues.append(error.localizedDescription)
                return s
            }
        }
        if Storage.exists(copy) {
            do {
                s.copy = try WeChatBundle.check(copy, copy: true)
                s.usage = try Usage.measure(copy)
            } catch { s.issues.append("副本 · " + error.localizedDescription) }
        }
        if Storage.exists(previous) {
            do { s.previous = try WeChatBundle.check(previous, copy: true) } catch {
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
            NSRunningApplication.runningApplications(withBundleIdentifier: WeChatBundle.copyID)
                .allSatisfy({ $0.isTerminated })
        else { throw DualError("请先退出微信 2，原版可继续运行。") }
    }

    public func verify() throws {
        _ = try WeChatBundle.verified(source, copy: false)
        if Storage.exists(copy) {
            try Storage.realDirectory(directory)
            _ = try WeChatBundle.verified(copy, copy: true)
        }
    }

    public enum Mode { case probe, create, rebuild }

    public func prepare(_ mode: Mode, icon: URL? = nil) throws -> Report {
        try withLock {
            let build = try WeChatBundle.verified(source, copy: false)
            guard build.version.hasPrefix("4.2.") else {
                throw DualError("验证版只对微信 4.2.x 开放测试，当前为 \(build.label)。")
            }
            if mode != .probe { try requireStopped() }
            if mode == .create && Storage.exists(copy) { throw DualError("目标已存在。创建不会覆盖现有副本。") }
            if mode == .rebuild {
                // The existing local signature may use an earlier entitlement set.
                // Do not launch it or copy any of its contents into the replacement.
                _ = try WeChatBundle.check(copy, copy: true)
                guard !Storage.exists(previous) else {
                    throw DualError("已保留上一版。再次重建前请先将备份移到废纸篓。")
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
            guard try WeChatBundle.verified(staged, copy: false) == build else {
                throw DualError("克隆期间应用版本变化，请重试。")
            }
            let before = try Usage.measure(staged)
            try WeChatBundle.prepare(staged, in: work, icon: icon)
            guard try WeChatBundle.verified(staged, copy: true) == build,
                try WeChatBundle.verified(source, copy: false) == build
            else {
                throw DualError("创建期间原版微信已变化，候选副本未安装。")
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
                _ = try WeChatBundle.check(copy, copy: true)
                try Storage.swap(staged, copy)
                do { try fm.moveItem(at: staged, to: previous) } catch {
                    retainWork = true
                    try Storage.swap(staged, copy)
                    retainWork = false
                    throw error
                }
            }
            return Report(build: build, initial: before, signed: after, installed: mode != .probe)
        }
    }

    public func rollback() throws {
        try withLock {
            try requireStopped()
            _ = try WeChatBundle.check(copy, copy: true)
            _ = try WeChatBundle.verified(previous, copy: true)
            try Storage.swap(copy, previous)
        }
    }

    public func trash(backup: Bool = false) throws {
        try withLock {
            try requireStopped()
            let target = backup ? previous : copy
            _ = try WeChatBundle.check(target, copy: true)
            guard backup || !Storage.exists(previous) else {
                throw DualError("请先处理上一版备份，移除副本不会自动删除备份。")
            }
            try fm.trashItem(at: target, resultingItemURL: nil)
        }
    }

    // Calls open by absolute path. Never terminate the original, even on a failed launch.
    public func launch(second: Bool, background: Bool = false) throws {
        let url = second ? copy : source
        func start() throws {
            _ = try WeChatBundle.verified(url, copy: second)
            if second && running(copy: true) == nil { try requireStopped() }
            _ = try command("/usr/bin/open", (background ? ["-g"] : []) + [url.path])
        }
        if second { try withLock(start) } else { try start() }
    }

    public func stopCopy() throws {
        try withLock {
            _ = try WeChatBundle.check(copy, copy: true)
            guard let app = running(copy: true) else { throw DualError("微信 2 没有运行。") }
            guard app.terminate() else { throw DualError("微信 2 未接受退出请求，请在应用内正常退出。") }
        }
    }
}
