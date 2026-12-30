import Darwin
import Foundation

public struct DualError: LocalizedError {
    public let message: String
    public let fault: Fault
    public let number: Int?
    public init(_ message: String, _ fault: Fault = .app, number: Int? = nil) {
        self.message = message
        self.fault = fault
        self.number = number
    }
    public var errorDescription: String? { message }
}

func posix(_ operation: String) -> DualError {
    let code = errno
    return DualError(
        "\(operation) · \(String(cString: strerror(code))) (\(code))", .system, number: Int(code))
}

public struct Usage: Codable, Equatable {
    public var logical: Int64 = 0
    public var exclusive: Int64? = 0
    public var files = 0

    // getattrlist returns a UInt32 length, an attribute_set_t and a packed off_t.
    private static func privateBytes(_ url: URL) -> Int64? {
        var request = attrlist()
        request.bitmapcount = UInt16(ATTR_BIT_MAP_COUNT)
        request.commonattr = UInt32(ATTR_CMN_RETURNED_ATTRS)
        request.forkattr = UInt32(ATTR_CMNEXT_PRIVATESIZE)
        let offset = MemoryLayout<UInt32>.size + MemoryLayout<attribute_set_t>.size
        var buffer = [UInt8](repeating: 0, count: offset + MemoryLayout<off_t>.size)
        return buffer.withUnsafeMutableBytes { raw in
            guard
                getattrlist(
                    url.path, &request, raw.baseAddress, raw.count,
                    UInt32(FSOPT_ATTR_CMN_EXTENDED | FSOPT_NOFOLLOW)) == 0,
                raw.loadUnaligned(as: UInt32.self) >= raw.count,
                raw.loadUnaligned(fromByteOffset: 4, as: attribute_set_t.self).forkattr == request.forkattr
            else { return nil }
            return raw.loadUnaligned(fromByteOffset: offset, as: off_t.self)
        }
    }

    public static func measure(_ package: URL) throws -> Usage {
        var result = Usage()
        var seen = Set<ino_t>()
        var failure: Error?
        guard
            let items = FileManager.default.enumerator(
                at: package, includingPropertiesForKeys: [],
                errorHandler: { _, error in
                    failure = error
                    return false
                })
        else {
            throw DualError(L("errors.readPackage"), .filesystem)
        }
        for case let url as URL in items {
            var s = stat()
            guard lstat(url.path, &s) == 0 else { throw posix(L("errors.stat")) }
            guard s.st_mode & S_IFMT == S_IFREG, seen.insert(s.st_ino).inserted else { continue }
            result.files += 1
            result.logical += s.st_size
            if let value = result.exclusive, let delta = privateBytes(url), delta >= 0 {
                result.exclusive = value + delta
            } else {
                result.exclusive = nil
            }
        }
        if let failure { throw failure }
        return result
    }

    public static func format(_ bytes: Int64?) -> String {
        guard let bytes else { return L("common.unknown") }
        if bytes == 0 { return "0 B" }
        let amount = Double(bytes)
        if amount >= 1_073_741_824 { return String(format: "%.2f GiB", amount / 1_073_741_824) }
        if amount >= 1_048_576 { return String(format: "%.2f MiB", amount / 1_048_576) }
        return String(format: "%.1f KiB", amount / 1024)
    }
}

enum Storage {
    static func checkVolume(_ source: URL, _ parent: URL, required: Int64) throws {
        var a = stat()
        var b = stat()
        var fs = statfs()
        guard stat(source.path, &a) == 0, stat(parent.path, &b) == 0,
            statfs(parent.path, &fs) == 0
        else { throw posix(L("errors.checkVolume")) }
        let format = withUnsafeBytes(of: &fs.f_fstypename) {
            String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
        }
        guard a.st_dev == b.st_dev, format == "apfs" else {
            throw DualError(L("errors.sameVolume"), .volume)
        }
        guard Int64(fs.f_bavail) * Int64(fs.f_bsize) >= required else {
            throw DualError(L("errors.space", Usage.format(required)), .capacity)
        }
    }

    static func clone(_ src: URL, to dst: URL) throws {
        // For recursive copyfile an existing directory is a parent, even with EXCL.
        guard !exists(dst) else { throw DualError(L("errors.target"), .conflict) }
        let flags = copyfile_flags_t(COPYFILE_CLONE | COPYFILE_RECURSIVE | COPYFILE_ALL | COPYFILE_EXCL)
        guard copyfile(src.path, dst.path, nil, flags) == 0 else { throw posix(L("errors.clone")) }
    }

    static func swap(_ a: URL, _ b: URL) throws {
        guard renamex_np(a.path, b.path, UInt32(RENAME_SWAP)) == 0 else { throw posix(L("errors.swap")) }
    }

    static func exists(_ url: URL) -> Bool {
        var s = stat()
        return lstat(url.path, &s) == 0
    }

    static func realDirectory(_ path: URL) throws {
        var s = stat()
        guard lstat(path.path, &s) == 0, s.st_mode & S_IFMT == S_IFDIR,
            path.resolvingSymlinksInPath().standardizedFileURL.path == path.standardizedFileURL.path
        else { throw DualError(L("errors.path", path.lastPathComponent), .unsafePath) }
    }

    // The lock is on the directory, so crashes don't leave a stale lock file.
    static func locked<T>(_ dir: URL, wait: Bool = false, operation: () throws -> T) throws -> T {
        try realDirectory(dir)
        let fd = open(dir.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard fd >= 0 else { throw posix(L("errors.folder")) }
        defer { close(fd) }
        guard flock(fd, wait ? LOCK_EX : LOCK_EX | LOCK_NB) == 0 else {
            throw DualError(L("errors.busy"), .lock)
        }
        return try operation()
    }
}
