import Foundation
import XCTest

@testable import DualCore

final class LocalizationTests: XCTestCase {
    func testAllLocalesHaveTheSameKeysAndArguments() throws {
        let english = try XCTUnwrap(Strings.tables[.english])
        XCTAssertGreaterThan(english.count, 200)
        let arguments = try NSRegularExpression(pattern: #"\{[0-9]+\}"#)
        func tokens(_ value: String) -> [String] {
            let text = value as NSString
            return arguments.matches(in: value, range: NSRange(location: 0, length: text.length))
                .map { text.substring(with: $0.range) }.sorted()
        }
        for language in Language.allCases where language != .system {
            let localized = try XCTUnwrap(Strings.tables[language])
            XCTAssertEqual(Set(localized.keys), Set(english.keys))
            for (key, value) in english {
                let translated = try XCTUnwrap(localized[key], key)
                XCTAssertFalse(translated.isEmpty, key)
                XCTAssertEqual(tokens(value), tokens(translated), key)
            }
        }
    }

    func testDisplayLanguageNeverChangesSlotIdentity() throws {
        XCTAssertEqual(Language.system.resolve(["zh-Hans-CN"]), .simplifiedChinese)
        XCTAssertEqual(Language.system.resolve(["de", "en-US", "zh-Hans"]), .english)
        XCTAssertEqual(Language.system.resolve(["fr"]), .english)
        let slot = Slot.second
        XCTAssertEqual(Strings.text("app.number", language: .english, values: ["2"]), "WeChat 2")
        XCTAssertEqual(Strings.text("app.number", language: .simplifiedChinese, values: ["2"]), "微信 2")
        XCTAssertEqual(slot.fileName, "微信 2.app")
        XCTAssertEqual(WeChatBundle(slot: slot).rewrite([:])["CFBundleName"] as? String, "微信 2")
        XCTAssertEqual(
            Strings.text("op.working", language: .english, values: ["%s{1}", "copy"]), "%s{1} · copy…")
    }

    func testDiagnosticWireValuesStillDecode() throws {
        let value = try JSONDecoder().decode(DiagnosticAction.self, from: Data("\"校验签名与权限\"".utf8))
        XCTAssertEqual(value, .verify)
        for action in DiagnosticAction.allCases { XCTAssertFalse(action.label.hasPrefix("action.")) }
        for fault in Fault.allCases { XCTAssertFalse(fault.label.hasPrefix("fault.")) }
        for route in AppRoute.allCases {
            XCTAssertFalse(route.title.hasPrefix("route."))
            XCTAssertFalse(route.detail.hasPrefix("route."))
        }
    }

    func testCompatibilityRulesAreConservative() {
        func route(_ id: String, _ version: String? = "4.2.1", _ source: Bool = true) -> AppRoute {
            Assessment.classify(name: "fake", id: id, version: version, atSource: source).route
        }
        XCTAssertEqual(route("com.tencent.xinWeChat"), .copy)
        XCTAssertEqual(route("com.tencent.xinWeChat", "4.2.1", false), .unknown)
        for version in [nil, "4.2.", "4.2.preview", "4.3.0", "4.20.1", "4.2.2..0"] {
            XCTAssertEqual(route("com.tencent.xinWeChat", version), .unknown)
        }
        XCTAssertEqual(route("ru.keepcoder.Telegram"), .builtIn)
        XCTAssertEqual(route("org.mozilla.firefox"), .profile)
        XCTAssertEqual(route("example.unverified"), .unknown)
        XCTAssertEqual(route(Slot.second.copyID), .unknown)
    }

    func testInspectionOnlyReadsTheChosenPackage() throws {
        let root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent(UUID().uuidString + ".app")
        defer { try? FileManager.default.removeItem(at: root) }
        let contents = root.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let info = contents.appendingPathComponent("Info.plist")
        try save(["CFBundlePackageType": "APPL", "CFBundleIdentifier": "com.google.Chrome"], to: info)
        let before = try Data(contentsOf: info)
        XCTAssertEqual(try Assessment.inspect(root).route, .profile)
        XCTAssertEqual(try Data(contentsOf: info), before)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: contents.path), ["Info.plist"])
        try FileManager.default.moveItem(at: info, to: root.appendingPathComponent("other.plist"))
        try FileManager.default.createSymbolicLink(atPath: info.path, withDestinationPath: "../other.plist")
        XCTAssertThrowsError(try Assessment.inspect(root))
    }
}
