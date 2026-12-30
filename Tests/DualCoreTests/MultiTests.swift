import Foundation
import XCTest

@testable import DualCore

final class MultiTests: XCTestCase {
    private var dir: URL!
    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("dual-multi-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
    }
    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: dir)
    }

    func testLegacyCompatibility() throws {
        let s = Slot.second
        XCTAssertEqual(s.id, 2)
        XCTAssertEqual(s.copyID, "com.tencent.xinWeChat.dualmac2")
        XCTAssertEqual(s.fileName, "微信 2.app")
        XCTAssertEqual(s.backupName, ".上一版.backup")
        XCTAssertEqual(s.markerValue, "wechat-second-v1")
        XCTAssertEqual(s.defaultTint, .blue)
        XCTAssertEqual(Slot(filename: s.backupName), s)
    }
    func testCatalogSortsAndSkipsAmbiguousNames() throws {
        let names = [
            "微信 10.app", ".微信-3-上一版.backup", "微信 2.app", ".上一版.backup",
            "微信 0.app", "微信 1.app", "微信 03.app", "微信 -1.app", "微信 +4.app", "微信 4.app.old", "微信.app",
            "微信 ４.app",
        ]
        for name in names {
            try FileManager.default.createDirectory(
                at: dir.appendingPathComponent(name), withIntermediateDirectories: false)
        }
        let result = try Slot.available(in: dir)
        XCTAssertEqual(result.map(\.id), [2, 3, 10])
        XCTAssertEqual(try Slot.next(after: Set(result).union([Slot(11)!])).id, 12)
        XCTAssertEqual(try Slot.next(after: []), .second)
        XCTAssertThrowsError(try Slot.next(after: [Slot(Int.max)!]))
        XCTAssertNil(Slot(1))
    }
    func testSlotsHaveSeparateGroupsAndMarkers() throws {
        let a = WeChatBundle(slot: .second)
        let b = WeChatBundle(slot: Slot(3)!)
        let original: Plist = [
            "CFBundleExecutable": "WeChat", "CFBundleVersion": "10", "CFBundleShortVersionString": "4.2.1",
        ]
        let root = dir.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        try save(a.rewrite(original), to: root.appendingPathComponent("Info.plist"))
        _ = try a.check(dir, copy: true)
        XCTAssertThrowsError(try b.check(dir, copy: true))
        XCTAssertNotEqual(a.copyID, b.copyID)
        XCTAssertNotEqual(a.slot.markerValue, b.slot.markerValue)
        let groups = b.filtered(a.filtered([:]))["com.apple.security.application-groups"] as? [String]
        XCTAssertEqual(groups, [b.slot.copyID])
    }
    func testBackupAndAliasConflictsCannotBeOverwritten() throws {
        let link = dir.appendingPathComponent("微信 3.app")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: dir)
        let engine = Manager(slot: Slot(3)!, directory: dir)
        XCTAssertNil(engine.status().copy)
        XCTAssertFalse(engine.status().issues.isEmpty)
        XCTAssertThrowsError(try engine.trash())
        XCTAssertTrue(Storage.exists(link))
    }

    // Runs in a fresh, isolated directory. Never launches the client or touches login data.
    func testRealAppCopiesInTempDirectory() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["DUALMAC_TEST_WECHAT"] == "1")
        let a = Manager(slot: Slot(3)!, directory: dir)
        let b = Manager(slot: Slot(4)!, directory: dir)
        let initial = try a.prepare(.create, tint: .violet)
        let other = try b.prepare(.create, tint: .orange)
        XCTAssertEqual(initial.initial.exclusive, 0)
        XCTAssertEqual(other.initial.exclusive, 0)
        try a.verify()
        try b.verify()
        XCTAssertThrowsError(try a.prepare(.create))
        XCTAssertEqual(try Slot.available(in: dir).map(\.id), [3, 4])
        XCTAssertEqual(a.status().iconTint, "violet")
        XCTAssertEqual(b.status().iconTint, "orange")
        _ = try a.prepare(.rebuild, tint: .rose)
        XCTAssertTrue(Storage.exists(a.previous))
        XCTAssertFalse(Storage.exists(b.previous))
        XCTAssertEqual(a.status().iconTint, "rose")
        XCTAssertThrowsError(try a.prepare(.rebuild))
        try a.rollback()
        XCTAssertEqual(a.status().iconTint, "violet")
        XCTAssertEqual(b.status().iconTint, "orange")
        try b.verify()
        try a.verify()
        XCTAssertEqual(try Slot.available(in: dir).map(\.id), [3, 4])
    }
}
