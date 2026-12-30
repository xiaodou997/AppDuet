import Foundation

/// Labels and UI preferences must never determine paths or the signed identity.
public struct Slot: Hashable, Identifiable, Comparable {
    public let id: Int
    public static let second = Slot(2)!

    public init?(_ number: Int) {
        guard number >= 2 else { return nil }
        id = number
    }

    public static func < (lhs: Slot, rhs: Slot) -> Bool { lhs.id < rhs.id }
    public var name: String { L("app.number", id) }
    // On-disk identity predates localization and never follows display preferences.
    var diskName: String { "微信 \(id)" }
    public var defaultTint: Tint { Tint.allCases[(id - 2) % Tint.allCases.count] }
    var copyID: String { "com.tencent.xinWeChat.dualmac\(id)" }
    var markerValue: String { self == .second ? "wechat-second-v1" : "wechat-\(id)-v1" }
    var backupName: String { self == .second ? ".上一版.backup" : ".微信-\(id)-上一版.backup" }
    var fileName: String { diskName + ".app" }

    init?(filename: String) {
        if filename == Self.second.backupName {
            self = .second
            return
        }
        for (prefix, suffix) in [("微信 ", ".app"), (".微信-", "-上一版.backup")] {
            guard filename.hasPrefix(prefix), filename.hasSuffix(suffix),
                let id = Int(filename.dropFirst(prefix.count).dropLast(suffix.count)),
                let slot = Slot(id), filename == slot.fileName || filename == slot.backupName
            else { continue }
            self = slot
            return
        }
        return nil
    }

    public static func available(in directory: URL = Manager.root) throws -> [Slot] {
        guard Storage.exists(directory) else { return [] }
        try Storage.realDirectory(directory)
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        return Set(names.compactMap { Slot(filename: $0) }).sorted()
    }

    /// Remember removed copies without reading private application containers.
    private static var prefs: UserDefaults { UserDefaults(suiteName: "local.dualmac.manager") ?? .standard }
    public static var remembered: Set<Slot> {
        Set((prefs.array(forKey: "usedSlots") as? [Int] ?? []).compactMap(Slot.init))
    }
    public static func remember(_ slots: Set<Slot>) {
        let known = remembered
        guard !slots.isSubset(of: known) else { return }
        prefs.set(known.union(slots).sorted().map(\.id), forKey: "usedSlots")
    }

    public static func next(after used: Set<Slot>) throws -> Slot {
        let largest = used.max()?.id ?? 1
        guard largest < Int.max, let next = Slot(largest + 1) else { throw DualError(L("errors.overflow")) }
        return next
    }
}
