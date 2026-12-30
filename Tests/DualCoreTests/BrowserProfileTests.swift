import AppKit
import XCTest

@testable import DualCore

final class BrowserProfileTests: XCTestCase {
    private var base: URL!
    private var root: URL!
    private var store: BrowserProfiles!
    override func setUpWithError() throws {
        base = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(
            "AppDuet test " + UUID().uuidString)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: false)
        root = base.appendingPathComponent("AppDuet/Chrome")
        store = BrowserProfiles(root: root, verify: {})
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: base) }

    func testAdaptersDeclareOnlyTheirOwnActions() {
        XCTAssertEqual(AppAdapter.catalog.count, Set(AppAdapter.catalog.map(\.id)).count)
        XCTAssertTrue(AppAdapter.wechat.capabilities.contains(.createCopy))
        XCTAssertFalse(AppAdapter.wechat.capabilities.contains(.launchProfile))
        XCTAssertFalse(AppAdapter.chrome.capabilities.contains(.createCopy))
        XCTAssertTrue(AppAdapter.chrome.capabilities.contains(.launchProfile))
        for id in ["org.mozilla.firefox", "ru.keepcoder.Telegram", "unknown"] {
            XCTAssertEqual(
                Assessment.classify(name: "sample", id: id, version: nil, atSource: true).capabilities,
                [.inspect])
        }
        XCTAssertEqual(
            Assessment.classify(name: "Chrome", id: AppAdapter.chrome.id, version: nil, atSource: false)
                .capabilities, [.inspect])
        XCTAssertEqual(
            Assessment.classify(name: "WeChat", id: AppAdapter.wechat.id, version: "9.9", atSource: true)
                .capabilities, [.inspect])
        XCTAssertTrue(
            Assessment.classify(name: "Chrome", id: AppAdapter.chrome.id, version: nil, atSource: true)
                .capabilities.contains(.createProfile))
    }

    func testProfilesUseOnlyUUIDPaths() throws {
        XCTAssertEqual(try store.list(), [])
        XCTAssertFalse(Storage.exists(root))
        let a = try store.create(label: "  Work  ")
        let b = try store.create(label: "../../private --other-argument")
        XCTAssertNotEqual(a.id, b.id)
        XCTAssertEqual(a.label, "Work")
        let aPath = try store.dataDirectory(a.id)
        let bPath = try store.dataDirectory(b.id)
        XCTAssertEqual(aPath.lastPathComponent, a.id.uuidString)
        XCTAssertEqual(bPath.deletingLastPathComponent().path, root.path)
        XCTAssertNotEqual(aPath.path, bPath.path)
        let args = try store.launchArguments(for: b.id)
        XCTAssertEqual(args.first, "--user-data-dir=" + bPath.path)
        XCTAssertFalse(args.joined().contains("--other-argument"))
        let loaded = BrowserProfiles(root: root, verify: {})
        XCTAssertEqual(try loaded.list(), [a, b])
    }

    func testArchiveRenameAndRestoreLeaveDataIntact() throws {
        let work = try store.create(label: "Work")
        let original = try store.dataDirectory(work.id)
        let marker = original.appendingPathComponent("fixture")
        try Data([1, 2, 3]).write(to: marker)
        try store.update(work.id, label: "公司")
        try store.update(work.id, archived: true)
        XCTAssertThrowsError(try store.launchArguments(for: work.id))
        XCTAssertThrowsError(try store.create(label: "公司"))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path).count, 2)
        try store.update(work.id, archived: false)
        XCTAssertEqual(try store.list().first?.label, "公司")
        XCTAssertEqual(try store.dataDirectory(work.id), original)
        XCTAssertEqual(try Data(contentsOf: marker), Data([1, 2, 3]))
        _ = try store.launchArguments(for: work.id)
    }

    func testBadLabelOrInvalidSourceDoesNotCreateData() throws {
        let invalid = BrowserProfiles(root: root, verify: { throw DualError("fixture") })
        XCTAssertThrowsError(try invalid.create(label: "one"))
        for value in ["  ", "one\ntwo", String(repeating: "x", count: 33)] {
            XCTAssertThrowsError(try store.create(label: value))
        }
        XCTAssertFalse(Storage.exists(root))
        let x = try store.create(label: "first")
        let y = try store.create(label: "second")
        XCTAssertThrowsError(try store.update(y.id, label: " FIRST "))
        XCTAssertThrowsError(try invalid.launchArguments(for: x.id))
        XCTAssertEqual(try store.list(), [x, y])
    }

    func testMissingDirectoryOrLinkNeverFallsBack() throws {
        let profile = try store.create(label: "work")
        let data = try store.dataDirectory(profile.id)
        try FileManager.default.removeItem(at: data)
        XCTAssertThrowsError(try store.launchArguments(for: profile.id))
        try FileManager.default.createSymbolicLink(at: data, withDestinationURL: base)
        XCTAssertThrowsError(try store.launchArguments(for: profile.id))
        XCTAssertThrowsError(try store.launchArguments(for: UUID()))
    }

    func testSymlinkedParentFailsBeforeWritingOutsideRoot() throws {
        try FileManager.default.createSymbolicLink(
            at: root.deletingLastPathComponent(), withDestinationURL: base)
        XCTAssertThrowsError(try store.create(label: "test"))
        XCTAssertFalse(Storage.exists(base.appendingPathComponent("Chrome")))
    }

    func testDamagedOrRedirectedIndexStopsCreation() throws {
        _ = try store.create(label: "temp")
        let index = root.appendingPathComponent("index.json")
        try Data([4, 5, 6]).write(to: index)
        XCTAssertThrowsError(try store.create(label: "another"))
        XCTAssertEqual(try Data(contentsOf: index), Data([4, 5, 6]))
        try FileManager.default.removeItem(at: index)
        let external = base.appendingPathComponent("external.json")
        try Data("[]".utf8).write(to: external)
        try FileManager.default.createSymbolicLink(at: index, withDestinationURL: external)
        XCTAssertThrowsError(try store.create(label: "another"))
        XCTAssertEqual(try Data(contentsOf: external), Data("[]".utf8))
    }

    func testInstalledChromeIdentityAndTemporaryDirectories() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["APPDUET_TEST_CHROME"] == "1")
        let real = BrowserProfiles(root: root, verify: BrowserProfiles.verifyChrome)
        let a = try real.create(label: "Temporary A")
        let b = try real.create(label: "Temporary B")
        XCTAssertNotEqual(try real.launchArguments(for: a.id), try real.launchArguments(for: b.id))
    }

    /// This separate opt-in launches fresh, empty browser profiles. Never terminate
    /// a process until its PID and the exact temporary data directory match.
    @MainActor
    func testLiveChromeProfiles() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["APPDUET_LIVE_CHROME"] == "1")
        let testRoot = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("AppDuet Live " + UUID().uuidString)
        let store = BrowserProfiles(root: testRoot, verify: BrowserProfiles.verifyChrome)
        let launcher = BrowserLauncher(store: store)
        let before = Set(
            NSRunningApplication.runningApplications(withBundleIdentifier: AppAdapter.chrome.id).map(
                \.processIdentifier))
        var owned: [NSRunningApplication] = []
        var safeToRemove = true
        defer {
            for app in owned where !app.isTerminated { _ = app.terminate() }
            if safeToRemove && owned.allSatisfy({ $0.isTerminated }) {
                try? FileManager.default.removeItem(at: testRoot)
            }
        }
        for name in ["First", "Second"] {
            let item = try store.create(label: name)
            let path = try store.dataDirectory(item.id)
            safeToRemove = false
            let app = try await launcher.open(item.id, activate: false)
            let pid = app.processIdentifier
            guard pid > 0, !before.contains(pid), app.bundleIdentifier == AppAdapter.chrome.id,
                !owned.contains(where: { $0.processIdentifier == pid })
            else {
                return XCTFail("Chrome did not start a new process.")
            }
            let args = try command("/bin/ps", ["-ww", "-p", String(pid), "-o", "command="])
            guard String(decoding: args, as: UTF8.self).contains("--user-data-dir=" + path.path) else {
                return XCTFail("Chrome did not use the temporary directory.")
            }
            owned.append(app)
            safeToRemove = true
            let state = path.appendingPathComponent("Local State")
            for _ in 0..<80 where !Storage.exists(state) {
                try await Task.sleep(nanoseconds: 150_000_000)
            }
            XCTAssertTrue(Storage.exists(state))
            let repeated = try await launcher.open(item.id, activate: false)
            XCTAssertEqual(repeated.processIdentifier, pid)
        }
        XCTAssertEqual(owned.count, 2)
        XCTAssertTrue(owned.allSatisfy { !$0.isTerminated })
        for app in owned {
            XCTAssertTrue(app.terminate())
            for _ in 0..<80 where !app.isTerminated { try await Task.sleep(nanoseconds: 150_000_000) }
            XCTAssertTrue(app.isTerminated)
        }
    }
}
