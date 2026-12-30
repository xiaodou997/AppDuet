import Foundation
import XCTest

@testable import DualCore

final class DiagnosticsTests: XCTestCase {
    private var root: URL!
    private var log: DiagnosticLog!
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(
            "dual-diag-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        log = DiagnosticLog(directory: root.appendingPathComponent("Logs"))
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }

    func testMetadataOnlyAndUserOnlyPermissions() throws {
        let unsafe = "/Users/private-alias/phone-and-token"
        let original = try Build(["CFBundleShortVersionString": "4.2.1", "CFBundleVersion": "270627"])
        let invalid = try Build(["CFBundleShortVersionString": "4.2.1", "CFBundleVersion": unsafe])
        let state = Snapshot(
            slot: 3, iconTint: unsafe, source: original, copy: invalid, sourcePID: 222223, copyPID: 222224,
            issues: [unsafe], path: unsafe)
        let err = DualError(unsafe, .sign, number: 7)
        let record = DiagnosticEvent(.rebuild, channel: .cli, slot: 3, error: err, state: state, now: now)
        try log.append(record)
        let result = try XCTUnwrap(try log.read(now: now).first)
        XCTAssertEqual(result.original, "4.2.1 (270627)")
        XCTAssertEqual(result.running, true)
        XCTAssertEqual(result.fault, .sign)
        XCTAssertEqual(result.code, 7)
        XCTAssertNil(result.copy)
        let output = try String(contentsOf: log.file, encoding: .utf8) + result.summary
        for value in ["private-alias", "phone-and-token", "222223", "222224"] {
            XCTAssertFalse(output.contains(value))
        }
        let permissions =
            try FileManager.default.attributesOfItem(atPath: log.file.path)[.posixPermissions] as? NSNumber
        XCTAssertEqual(permissions?.intValue, 0o600)
        let folderPermissions =
            try FileManager.default.attributesOfItem(atPath: log.directory.path)[.posixPermissions]
            as? NSNumber
        XCTAssertEqual(folderPermissions?.intValue, 0o700)
    }
    func testObservedExitDoesNotClaimCrash() throws {
        let event = DiagnosticEvent(
            .observe, slot: 2, wake: now.addingTimeInterval(-30), launch: now.addingTimeInterval(-490),
            now: now)
        XCTAssertNil(event.fault)
        XCTAssertEqual(event.secondsSinceWake, 30)
        XCTAssertEqual(event.lifetimeSeconds, 490)
        XCTAssertFalse(event.summary.contains("崩溃"))
        let error = NSError(
            domain: "NotForLogging", code: 123, userInfo: [NSLocalizedDescriptionKey: "secret"])
        let failure = DiagnosticEvent(.verify, slot: 2, error: error)
        XCTAssertEqual(failure.fault, .other)
        XCTAssertEqual(failure.code, 123)
        XCTAssertFalse(failure.summary.contains("NotForLogging"))
        XCTAssertFalse(failure.summary.contains("secret"))
    }
    func testRepeatedScanIssuesAreCoalescedButActionsAreRetained() throws {
        for offset in [0.0, 2, 3605] {
            for action in [DiagnosticAction.scan, .mismatch, .launch] {
                try log.append(DiagnosticEvent(action, slot: 3, now: now.addingTimeInterval(offset)))
            }
        }
        try log.append(DiagnosticEvent(.scan, slot: 4, now: now.addingTimeInterval(3606)))
        let active = try log.read(now: now.addingTimeInterval(3606))
        XCTAssertEqual(active.count, 8)
        XCTAssertEqual(active.first?.slot, 4)
        XCTAssertEqual(active.filter { $0.action == .launch }.count, 3)
    }
    func testRetentionCountExpiryAndClear() throws {
        let events = (0..<DiagnosticLog.limit).map {
            DiagnosticEvent(.mark, slot: 2, now: now.addingTimeInterval(Double($0)))
        }
        _ = try log.read(now: now)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(events).write(to: log.file)
        let time = now.addingTimeInterval(Double(DiagnosticLog.limit))
        try log.append(DiagnosticEvent(.launch, slot: 2, now: time))
        let saved = try log.read(now: time)
        XCTAssertEqual(saved.count, DiagnosticLog.limit)
        XCTAssertEqual(saved.first?.action, .launch)
        XCTAssertEqual(saved.last?.id, events[1].id)
        XCTAssertTrue(try log.read(now: time.addingTimeInterval(DiagnosticLog.retention + 1)).isEmpty)
        try log.append(DiagnosticEvent(.mark, slot: 2))
        try log.clear()
        XCTAssertTrue(try log.read().isEmpty)
    }
    func testConcurrentWriters() throws {
        let target = try XCTUnwrap(log)
        DispatchQueue.concurrentPerform(iterations: 12) { index in
            do { try target.append(DiagnosticEvent(.mark, slot: index + 2)) } catch {
                XCTFail("write failed")
            }
        }
        XCTAssertEqual(Set(try log.read().compactMap(\.slot)), Set(2...13))
    }
    func testLogWillNotFollowSymbolicLinks() throws {
        let target = root.appendingPathComponent("untouched")
        try Data("untouched".utf8).write(to: target)
        _ = try log.read()
        try FileManager.default.createSymbolicLink(at: log.file, withDestinationURL: target)
        XCTAssertThrowsError(try log.append(DiagnosticEvent(.mark)))
        XCTAssertThrowsError(try log.clear())
        XCTAssertEqual(try String(contentsOf: target, encoding: .utf8), "untouched")
    }
}
