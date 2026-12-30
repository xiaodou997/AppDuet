import Foundation
import XCTest

@testable import DualCore

final class DualCoreTests: XCTestCase {
    private var base: URL!
    override func setUpWithError() throws {
        base = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("dual-test-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: false)
    }
    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: base)
    }

    private var sourceInfo: Plist {
        [
            "CFBundleIdentifier": WeChatBundle.originalID, "CFBundleExecutable": "WeChat",
            "CFBundleShortVersionString": "4.2.1", "CFBundleVersion": "270627",
            "CFBundleURLTypes": ["weixin"], "CFBundleDocumentTypes": ["file"], "TeamIdentifier": "original",
        ]
    }

    func testMetadataStableAndNoURLHijack() throws {
        let original = sourceInfo
        let first = WeChatBundle.rewrite(original)
        let second = WeChatBundle.rewrite(original)
        XCTAssertEqual(first["CFBundleIdentifier"] as? String, second["CFBundleIdentifier"] as? String)
        XCTAssertNotEqual(first["CFBundleIdentifier"] as? String, original["CFBundleIdentifier"] as? String)
        XCTAssertNotNil(original["CFBundleURLTypes"])
        for key in ["CFBundleURLTypes", "CFBundleDocumentTypes", "TeamIdentifier"] {
            XCTAssertNil(first[key])
        }
        XCTAssertEqual(try Build(first), try Build(original))
    }

    func testSandboxDoesNotReuseSourceIdentity() {
        let p: Plist = [
            "com.apple.security.app-sandbox": true, "com.apple.security.network.client": true,
            "com.apple.application-identifier": "vendor", "keychain-access-groups": ["vendor.shared"],
            "com.apple.security.application-groups": ["vendor.group"],
            "com.apple.developer.team-identifier": "vendor",
        ]
        let result = WeChatBundle.filtered(p)
        XCTAssertEqual(result.count, 3)
        XCTAssertEqual(result["com.apple.security.app-sandbox"] as? Bool, true)
        XCTAssertEqual(result["com.apple.security.network.client"] as? Bool, true)
        XCTAssertEqual(result["com.apple.security.application-groups"] as? [String], [WeChatBundle.copyID])
        XCTAssertNil(WeChatBundle.filtered([:])["com.apple.security.app-sandbox"])
    }

    func testAppIdentityAndManagedMarkerRequired() throws {
        let contents = base.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: false)
        let file = contents.appendingPathComponent("Info.plist")
        try save(sourceInfo, to: file)
        XCTAssertThrowsError(try WeChatBundle.check(base, copy: true))
        var renamed = sourceInfo
        renamed["CFBundleIdentifier"] = WeChatBundle.copyID
        try save(renamed, to: file)
        XCTAssertThrowsError(try WeChatBundle.check(base, copy: true))
        try save(WeChatBundle.rewrite(sourceInfo), to: file)
        XCTAssertEqual(try WeChatBundle.check(base, copy: true).number, "270627")
        XCTAssertThrowsError(try WeChatBundle.verified(base, copy: true))
    }

    func testRejectAliasAndDanglingLink() throws {
        let link = base.appendingPathComponent("alias")
        let nested = base.appendingPathComponent("actual")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: nested)
        XCTAssertTrue(Storage.exists(link))
        XCTAssertThrowsError(try Storage.realDirectory(link))
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: false)
        XCTAssertThrowsError(try Storage.realDirectory(link))
    }

    func testLockIsExclusiveAndReleased() throws {
        try Storage.locked(base) {
            XCTAssertThrowsError(try Storage.locked(base) { XCTFail("double lock") })
        }
        XCTAssertNoThrow(try Storage.locked(base) {})
    }

    func testClonePreservesOriginalAndRefusesOverwrite() throws {
        let fm = FileManager.default
        let from = base.appendingPathComponent("sample.app")
        let target = base.appendingPathComponent("copy.app")
        try fm.createDirectory(at: from, withIntermediateDirectories: false)
        let file = from.appendingPathComponent("large")
        let bytes = Data(repeating: 17, count: 1_048_576)
        try bytes.write(to: file)
        try fm.createSymbolicLink(
            atPath: from.appendingPathComponent("link").path, withDestinationPath: "large")
        try Storage.checkVolume(from, base, required: 1_048_576)
        XCTAssertThrowsError(try Storage.checkVolume(from, base, required: Int64.max))
        try Storage.clone(from, to: target)
        let result = try Usage.measure(target)
        XCTAssertEqual(result.files, 1)
        XCTAssertEqual(result.logical, 1_048_576)
        if let count = result.exclusive { XCTAssertEqual(count, 0) }
        XCTAssertEqual(
            try fm.destinationOfSymbolicLink(atPath: target.appendingPathComponent("link").path), "large")
        try Data([1, 2, 3]).write(to: target.appendingPathComponent("large"))
        XCTAssertEqual(try Data(contentsOf: file), bytes)
        XCTAssertThrowsError(try Storage.clone(from, to: target))
        XCTAssertEqual(try Data(contentsOf: target.appendingPathComponent("large")), Data([1, 2, 3]))
    }

    func testRollbackTwicePreservesBoth() throws {
        let first = base.appendingPathComponent("current")
        let prior = base.appendingPathComponent("backup")
        try Data([1]).write(to: first)
        XCTAssertThrowsError(try Storage.swap(first, prior))
        try Data([2]).write(to: prior)
        try Storage.swap(first, prior)
        XCTAssertEqual(try Data(contentsOf: first), Data([2]))
        try Storage.swap(first, prior)
        XCTAssertEqual(try Data(contentsOf: first), Data([1]))
        XCTAssertEqual(try Data(contentsOf: prior), Data([2]))
    }
}
